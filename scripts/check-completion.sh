#!/usr/bin/env bash
# fable-orchestration: Stop hook.
# Blocks an ordinary completion claim while a material edit has not been followed
# by recorded validation (pass) or a truthful blocked outcome.
#
# Loop safety, in order:
#   1. If stop_hook_active is true (this stop was already forced to continue by a
#      Stop hook), never block again.
#   2. A hard cap of MAX_BLOCKS blocks per pending validation cycle.
# Fail-open on any parse problem: this hook must never brick a session.
set -u

MAX_BLOCKS=2

state_root() {
  if [ -n "${CLAUDE_PLUGIN_DATA:-}" ]; then
    printf '%s' "${CLAUDE_PLUGIN_DATA}/state"
  else
    printf '%s' "${XDG_CACHE_HOME:-$HOME/.cache}/fable-orchestration/state"
  fi
}

input="$(cat 2>/dev/null || true)"
[ -n "$input" ] || exit 0

json_get() {
  key="$1"
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$input" | jq -r ".${key} // empty" 2>/dev/null || true
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$input" | python3 -c '
import json, sys
try:
    cur = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for part in sys.argv[1].split("."):
    if isinstance(cur, dict) and part in cur:
        cur = cur[part]
    else:
        sys.exit(0)
if isinstance(cur, (str, int, float, bool)):
    print(cur)
' "$key" 2>/dev/null || true
  fi
}

# Never re-block a stop that a Stop hook already forced to continue.
stop_hook_active="$(json_get stop_hook_active)"
[ "$stop_hook_active" = "true" ] || [ "$stop_hook_active" = "True" ] && exit 0

session_id="$(json_get session_id | tr -cd 'A-Za-z0-9._-')"
[ -n "$session_id" ] || exit 0

root="$(state_root)"
dir="${root}/sessions/${session_id}"
state="${dir}/state"
[ -f "$state" ] || exit 0

get() { sed -n "s/^$1=//p" "$state" 2>/dev/null | head -n1; }

pending="$(get pending)"
status="$(get status)"
[ "$pending" = "1" ] || exit 0
[ "$status" = "blocked" ] && exit 0

block_count="$(get block_count)"
case "$block_count" in (*[!0-9]*|'') block_count=0 ;; esac
if [ "$block_count" -ge "$MAX_BLOCKS" ]; then
  # Cap reached: allow the stop rather than loop forever.
  exit 0
fi

# Persist the incremented counter (atomic rewrite of just this key).
tmp="${dir}/state.tmp.$$"
if grep -v '^block_count=' "$state" >"$tmp" 2>/dev/null; then
  printf 'block_count=%s\n' "$((block_count + 1))" >>"$tmp"
  mv -f "$tmp" "$state" 2>/dev/null
else
  rm -f "$tmp" 2>/dev/null
fi

# Resolve this plugin's root from the script's own location, so guidance works
# wherever the plugin is installed.
plugin_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." 2>/dev/null && pwd)"
last_file="$(get last_material_file)"

{
  echo "[fable-orchestration] Verification gate: a material change has not been independently validated."
  [ -n "$last_file" ] && echo "Most recent material edit: ${last_file}"
  echo ""
  echo "Before claiming completion:"
  echo "  1. Have the 'verifier' agent (or the project's deterministic checks) verify the change against its acceptance criteria."
  echo "  2. Record the outcome:"
  echo "     \"${plugin_root}/scripts/record-validation.sh\" pass --session ${session_id}"
  echo "     (use 'fail' after a failed verification, or 'blocked' if verification is genuinely impossible)"
  echo ""
  echo "A truthful BLOCKED report is allowed: record 'blocked' and explain the blocker. Never record 'pass' without evidence."
} >&2
exit 2
