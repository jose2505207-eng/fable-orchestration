#!/usr/bin/env bash
# fable-orchestration: record the outcome of independent validation.
#
# Usage:
#   record-validation.sh <pass|fail|blocked> [--session <session-id>]
#
# pass    - validation succeeded; the completion gate opens.
# fail    - validation failed; the gate stays closed (one targeted repair, then
#           re-verify and record again).
# blocked - validation could not be performed; the gate opens ONLY for a truthful
#           BLOCKED report.
#
# Without --session, the most recent session that recorded a material change is
# used. State lives outside version-controlled source.
set -u

state_root() {
  if [ -n "${CLAUDE_PLUGIN_DATA:-}" ]; then
    printf '%s' "${CLAUDE_PLUGIN_DATA}/state"
  else
    printf '%s' "${XDG_CACHE_HOME:-$HOME/.cache}/fable-orchestration/state"
  fi
}

usage() {
  echo "usage: record-validation.sh <pass|fail|blocked> [--session <session-id>]" >&2
  exit 64
}

[ $# -ge 1 ] || usage
outcome="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
shift

session_id=""
while [ $# -gt 0 ]; do
  case "$1" in
    --session)
      [ $# -ge 2 ] || usage
      session_id="$2"; shift 2 ;;
    *) usage ;;
  esac
done

case "$outcome" in
  pass|fail|blocked) ;;
  *)
    echo "record-validation.sh: outcome must be pass, fail or blocked (got: ${outcome})" >&2
    exit 64 ;;
esac

root="$(state_root)"

if [ -z "$session_id" ] && [ -f "${root}/current-session" ]; then
  session_id="$(head -n1 "${root}/current-session" 2>/dev/null || true)"
fi
session_id="$(printf '%s' "$session_id" | tr -cd 'A-Za-z0-9._-')"

if [ -z "$session_id" ]; then
  echo "record-validation.sh: no session to record against." >&2
  echo "No material change has been marked yet, or state was cleared." >&2
  echo "Pass an explicit id: record-validation.sh ${outcome} --session <session-id>" >&2
  exit 1
fi

dir="${root}/sessions/${session_id}"
if [ ! -f "${dir}/state" ]; then
  echo "record-validation.sh: no recorded material change for session '${session_id}'." >&2
  echo "Nothing to validate; the completion gate is not active for this session." >&2
  exit 1
fi

now="$(date +%s 2>/dev/null || printf '0')"
case "$outcome" in
  pass)    pending=0 ;;
  blocked) pending=0 ;;
  fail)    pending=1 ;;
esac

# Preserve the last material file for context; rewrite the rest atomically.
last_file="$(sed -n 's/^last_material_file=//p' "${dir}/state" 2>/dev/null | head -n1)"
last_epoch="$(sed -n 's/^last_material_epoch=//p' "${dir}/state" 2>/dev/null | head -n1)"
tmp="${dir}/state.tmp.$$"
{
  printf 'pending=%s\n' "$pending"
  printf 'status=%s\n' "$outcome"
  printf 'last_material_epoch=%s\n' "${last_epoch:-0}"
  printf 'last_material_file=%s\n' "$last_file"
  printf 'last_validation_epoch=%s\n' "$now"
  printf 'block_count=0\n'
} >"$tmp" && mv -f "$tmp" "${dir}/state"

printf '%s\t%s\n' "$now" "$outcome" >>"${dir}/history" 2>/dev/null || true

case "$outcome" in
  pass)
    echo "Recorded: validation PASSED for session ${session_id}. Completion gate open." ;;
  fail)
    echo "Recorded: validation FAILED for session ${session_id}. Gate stays closed."
    echo "Delegate ONE narrowly targeted repair, re-verify, then record again." ;;
  blocked)
    echo "Recorded: validation BLOCKED for session ${session_id}."
    echo "You may finish ONLY with a truthful BLOCKED report explaining the blocker." ;;
esac
exit 0
