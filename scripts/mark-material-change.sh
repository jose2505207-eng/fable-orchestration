#!/usr/bin/env bash
# fable-orchestration: PostToolUse hook for Edit|Write|MultiEdit|NotebookEdit.
# If the edited file is material (code/tests/config/deps/schemas/infra/security/
# data/public interfaces), record that validation is now required for this session.
#
# State lives OUTSIDE version-controlled source, keyed by session id.
# This hook must never break a session: on any parse problem it exits 0 (fail-open).
set -u

state_root() {
  if [ -n "${CLAUDE_PLUGIN_DATA:-}" ]; then
    printf '%s' "${CLAUDE_PLUGIN_DATA}/state"
  else
    printf '%s' "${XDG_CACHE_HOME:-$HOME/.cache}/fable-orchestration/state"
  fi
}

input="$(cat 2>/dev/null || true)"
[ -n "$input" ] || exit 0

# Extract a dotted key from the stdin JSON. Prefers jq; falls back to python3.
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

session_id="$(json_get session_id)"
file_path="$(json_get tool_input.file_path)"
[ -n "$file_path" ] || file_path="$(json_get tool_input.notebook_path)"

# Without a session id or a target path there is nothing to track.
[ -n "$session_id" ] && [ -n "$file_path" ] || exit 0

# Sanitize the session id before using it as a directory name.
session_id="$(printf '%s' "$session_id" | tr -cd 'A-Za-z0-9._-')"
[ -n "$session_id" ] || exit 0

root="$(state_root)"

# Ignore edits to state/temp locations — they are never material.
case "$file_path" in
  "$root"/*|/tmp/*|"${TMPDIR:-/nonexistent-tmpdir}"/*|*/.git/*) exit 0 ;;
esac

# Non-material: prose documentation and media. Everything else is treated as
# material by default (the conservative, deterministic choice).
base="$(basename "$file_path")"
case "$base" in
  *.md|*.markdown|*.mdx|*.rst|*.txt|*.adoc|*.org) exit 0 ;;
  *.png|*.jpg|*.jpeg|*.gif|*.svg|*.ico|*.webp|*.pdf) exit 0 ;;
  LICENSE|LICENSE.*|NOTICE|NOTICE.*|CHANGELOG|CHANGELOG.*|AUTHORS|CONTRIBUTORS) exit 0 ;;
esac

dir="${root}/sessions/${session_id}"
mkdir -p "$dir" 2>/dev/null || exit 0

now="$(date +%s 2>/dev/null || printf '0')"
# One-line-per-key state file, written atomically. Paths are stored with
# newlines stripped so the file stays line-parseable.
safe_path="$(printf '%s' "$file_path" | tr -d '\n\r')"
tmp="${dir}/state.tmp.$$"
{
  printf 'pending=1\n'
  printf 'status=required\n'
  printf 'last_material_epoch=%s\n' "$now"
  printf 'last_material_file=%s\n' "$safe_path"
  printf 'block_count=0\n'
} >"$tmp" 2>/dev/null && mv -f "$tmp" "${dir}/state" 2>/dev/null

# Pointer so record-validation.sh can find the active session without stdin JSON.
printf '%s\n' "$session_id" >"${root}/current-session" 2>/dev/null

exit 0
