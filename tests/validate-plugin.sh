#!/usr/bin/env bash
# Non-destructive structural validation of the fable-orchestration plugin.
# Read-only: never modifies the repository or any global configuration.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

# ---------------------------------------------------------------- expected files
EXPECTED_FILES="
.claude-plugin/plugin.json
.claude-plugin/marketplace.json
agents/explorer.md
agents/implementer.md
agents/verifier.md
skills/orchestrated-development/SKILL.md
hooks/hooks.json
scripts/mark-material-change.sh
scripts/record-validation.sh
scripts/check-completion.sh
templates/PROJECT_CLAUDE.md
templates/GLOBAL_CLAUDE_SNIPPET.md
tests/validate-plugin.sh
tests/smoke-test.md
LICENSE
README.md
"
for f in $EXPECTED_FILES; do
  if [ -f "$ROOT/$f" ]; then ok "exists: $f"; else bad "missing: $f"; fi
done

# ------------------------------------------------------------------- valid JSON
json_valid() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -m json.tool "$1" >/dev/null 2>&1
  elif command -v jq >/dev/null 2>&1; then
    jq -e . "$1" >/dev/null 2>&1
  else
    return 2
  fi
}
for j in .claude-plugin/plugin.json .claude-plugin/marketplace.json hooks/hooks.json; do
  if json_valid "$ROOT/$j"; then
    ok "valid JSON: $j"
  elif [ $? -eq 2 ]; then
    bad "cannot validate JSON (need python3 or jq): $j"
  else
    bad "invalid JSON: $j"
  fi
done

# --------------------------------------------------- manifest identity + version
if grep -q '"name": *"fable-orchestration"' "$ROOT/.claude-plugin/plugin.json"; then
  ok "plugin.json name is fable-orchestration"
else
  bad "plugin.json name is not fable-orchestration"
fi
if grep -q '"version": *"0\.1\.0"' "$ROOT/.claude-plugin/plugin.json"; then
  ok "plugin.json version is 0.1.0"
else
  bad "plugin.json version is not 0.1.0"
fi
if grep -q '"name": *"fable-orchestration"' "$ROOT/.claude-plugin/marketplace.json"; then
  ok "marketplace.json exposes plugin fable-orchestration"
else
  bad "marketplace.json does not expose plugin fable-orchestration"
fi

# ------------------------------------------------------------ agent frontmatter
fm() { awk '/^---[[:space:]]*$/ { n++; next } n == 1 { print } n >= 2 { exit }' "$1"; }
fm_get() { fm "$1" | sed -n "s/^$2:[[:space:]]*//p" | head -n 1; }

check_agent() { # file expected_model expected_tools_csv forbidden_tools_regex
  file="$1" want_model="$2" want_tools="$3" forbid="$4"
  path="$ROOT/agents/$file"
  [ -f "$path" ] || { bad "agent missing: $file"; return; }

  for key in name description model tools; do
    if [ -n "$(fm_get "$path" "$key")" ]; then
      ok "$file frontmatter has '$key'"
    else
      bad "$file frontmatter missing '$key'"
    fi
  done

  model="$(fm_get "$path" model)"
  if [ "$model" = "$want_model" ]; then
    ok "$file model is exactly '$want_model'"
  else
    bad "$file model is '$model' (expected '$want_model')"
  fi

  tools_norm="$(fm_get "$path" tools | tr -d ' ')"
  if [ "$tools_norm" = "$want_tools" ]; then
    ok "$file tools are exactly [$want_tools]"
  else
    bad "$file tools are [$tools_norm] (expected [$want_tools])"
  fi

  if printf '%s' "$tools_norm" | grep -Eq "$forbid"; then
    bad "$file grants a forbidden tool (matched: $forbid)"
  else
    ok "$file grants no forbidden tools"
  fi
}

check_agent explorer.md    haiku           "Read,Grep,Glob"                 '(^|,)(Bash|Edit|Write|MultiEdit|NotebookEdit|Task|Agent)(,|$)'
check_agent implementer.md claude-sonnet-5 "Read,Grep,Glob,Edit,Write,Bash" '(^|,)(Task|Agent)(,|$)'
check_agent verifier.md    claude-sonnet-5 "Read,Grep,Glob,Bash"            '(^|,)(Edit|Write|MultiEdit|NotebookEdit|Task|Agent)(,|$)'

# --------------------------------------------------------------- skill present
if [ -n "$(fm_get "$ROOT/skills/orchestrated-development/SKILL.md" description)" ]; then
  ok "SKILL.md has a description"
else
  bad "SKILL.md missing description frontmatter"
fi

# ---------------------------------------------------------- hook configuration
HOOKS="$ROOT/hooks/hooks.json"
if grep -q '"PostToolUse"' "$HOOKS" && grep -q '"Stop"' "$HOOKS"; then
  ok "hooks.json defines PostToolUse and Stop events"
else
  bad "hooks.json missing PostToolUse and/or Stop events"
fi

if grep '"command":' "$HOOKS" | grep -vq 'CLAUDE_PLUGIN_ROOT'; then
  bad "hooks.json has a command not using \${CLAUDE_PLUGIN_ROOT}"
else
  ok "all hook commands use \${CLAUDE_PLUGIN_ROOT} (no hardcoded install path)"
fi

# Each script referenced by hooks.json must exist and be executable.
refs="$(grep -o 'CLAUDE_PLUGIN_ROOT}[^"\\]*\.sh' "$HOOKS" | sed 's/^CLAUDE_PLUGIN_ROOT}//')"
if [ -z "$refs" ]; then
  bad "hooks.json references no scripts"
fi
for r in $refs; do
  if [ -x "$ROOT$r" ]; then
    ok "hook script exists and is executable: $r"
  else
    bad "hook script missing or not executable: $r"
  fi
done

for s in scripts/mark-material-change.sh scripts/record-validation.sh scripts/check-completion.sh tests/validate-plugin.sh; do
  if [ -x "$ROOT/$s" ]; then ok "executable: $s"; else bad "not executable: $s"; fi
done

# Loop-safety: the Stop hook must honor stop_hook_active and cap its blocks.
if grep -q 'stop_hook_active' "$ROOT/scripts/check-completion.sh" \
  && grep -q 'MAX_BLOCKS' "$ROOT/scripts/check-completion.sh"; then
  ok "Stop hook has stop_hook_active check and block cap"
else
  bad "Stop hook missing stop_hook_active check or block cap"
fi

# ----------------------------------- content scans (everything except tests/)
SCAN_DIRS=".claude-plugin agents skills hooks scripts templates"
SCAN_FILES="README.md LICENSE"

scan() { # regex description
  hits=""
  for d in $SCAN_DIRS; do
    h="$(grep -rEln -e "$1" "$ROOT/$d" 2>/dev/null || true)"
    [ -n "$h" ] && hits="$hits $h"
  done
  for f in $SCAN_FILES; do
    grep -Eq -e "$1" "$ROOT/$f" 2>/dev/null && hits="$hits $ROOT/$f"
  done
  if [ -n "$hits" ]; then
    bad "$2:$hits"
  else
    ok "$2: none found"
  fi
}

scan '/home/[A-Za-z0-9_]+|/Users/[A-Za-z0-9_]+' "hardcoded home-directory paths"
scan 'git +push +(-f|--force)|git +reset +--hard|git +clean +-[a-z]*f|git +branch +-D|git +push +[^ ]+ +--delete' \
  "destructive Git commands in shipped content"
scan '-----BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{30,}' \
  "potential secrets"

# Extra: hook scripts must never invoke git at all (verification of executable surface).
if grep -En '(^|[^a-zA-Z_.-])git ' "$ROOT"/scripts/*.sh >/dev/null 2>&1; then
  bad "hook scripts invoke git"
else
  ok "hook scripts never invoke git"
fi

# ---------------------------------------------------------------------- summary
echo ""
echo "passed: $PASS  failed: $FAIL"
if [ "$FAIL" -gt 0 ]; then exit 1; fi
exit 0
