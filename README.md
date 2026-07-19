# fable-orchestration

A Claude Code plugin that standardizes a cost-aware **orchestrator → worker →
verifier** development workflow across repositories. The main Fable 5 session
stays the architect, orchestrator, and final judge; cheap models do the
mechanical work; material changes cannot be claimed complete until they are
independently validated.

## What it does

- Routes **unfamiliar discovery** to a read-only Haiku `explorer` so codebase
  spelunking never pollutes the orchestrator's context.
- Routes **bounded implementation** to a Sonnet 5 `implementer` with explicit
  acceptance criteria and boundaries.
- Routes **independent verification** to a read-only Sonnet 5 `verifier` that
  runs deterministic checks and returns exactly one verdict: PASS, FAIL, or
  BLOCKED.
- Enforces a **hook-based completion gate**: after a material file edit, an
  ordinary "done" is blocked until a validation outcome (`pass`, `fail`, or
  `blocked`) is recorded. One targeted repair cycle is allowed after a FAIL.
- Keeps **trivial work trivial**: typos and prose edits skip the machinery
  entirely.

## Architecture

```
fable-orchestration/
├── .claude-plugin/
│   ├── plugin.json          # plugin manifest
│   └── marketplace.json     # marketplace catalog exposing this repo
├── agents/
│   ├── explorer.md          # haiku · Read, Grep, Glob (read-only)
│   ├── implementer.md       # claude-sonnet-5 · Read, Grep, Glob, Edit, Write, Bash
│   └── verifier.md          # claude-sonnet-5 · Read, Grep, Glob, Bash (no writes)
├── skills/
│   └── orchestrated-development/SKILL.md   # the protocol Fable follows
├── hooks/hooks.json         # PostToolUse (mark) + Stop (gate)
├── scripts/
│   ├── mark-material-change.sh   # records "validation required" after material edits
│   ├── record-validation.sh      # records pass | fail | blocked
│   └── check-completion.sh       # Stop hook: blocks unvalidated completion claims
├── templates/               # CLAUDE.md snippets (global + per-project)
└── tests/                   # structural validation + manual smoke scenarios
```

Validation state is stored per-session outside version-controlled source, in
`$CLAUDE_PLUGIN_DATA/state` when Claude Code provides it, else
`${XDG_CACHE_HOME:-~/.cache}/fable-orchestration/state`.

## Installation

### From a local path

```bash
claude plugin marketplace add /path/to/fable-orchestration
claude plugin install fable-orchestration@fable-orchestration-marketplace
```

### From the marketplace repository (after publishing to GitHub)

```bash
claude plugin marketplace add jose2505207-eng/fable-orchestration
claude plugin install fable-orchestration@fable-orchestration-marketplace
```

Restart Claude Code (or start a new session) after installing.

### Forking this framework

Owner, author, and repository metadata live in `.claude-plugin/plugin.json`,
`.claude-plugin/marketplace.json`, and this README. If you fork this repo,
replace those values with your own; the repository URL doubles as the homepage,
and the license URL is `<repo>/blob/main/LICENSE`.

## Updating

```bash
claude plugin marketplace update fable-orchestration-marketplace
claude plugin update fable-orchestration
```

Then restart Claude Code to apply.

## Global CLAUDE.md snippet

To make orchestration the default in every session, append the contents of
[`templates/GLOBAL_CLAUDE_SNIPPET.md`](templates/GLOBAL_CLAUDE_SNIPPET.md) to
`~/.claude/CLAUDE.md`:

```bash
cat templates/GLOBAL_CLAUDE_SNIPPET.md >> ~/.claude/CLAUDE.md
```

## Project-specific instructions

Copy [`templates/PROJECT_CLAUDE.md`](templates/PROJECT_CLAUDE.md) to a
repository's `CLAUDE.md` and fill in the placeholders (commands, gates,
protected boundaries). Project files hold only project facts — the general
workflow lives in this plugin and is not duplicated per repo.

## Verification

```bash
tests/validate-plugin.sh              # structural checks (files, JSON, models, tool limits, hooks)
claude plugin validate .              # Claude Code's own manifest validation
claude plugin validate . --strict     # CI mode: warnings are errors
```

`tests/smoke-test.md` lists seven manual end-to-end scenarios with expected
routing and completion behavior.

## Uninstallation

```bash
claude plugin uninstall fable-orchestration
claude plugin marketplace remove fable-orchestration-marketplace
```

Optionally remove cached state: `rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/fable-orchestration"`
(and the plugin's data dir if `CLAUDE_PLUGIN_DATA` was in use), and delete the
snippet block from `~/.claude/CLAUDE.md`.

## Versioning

Semantic versioning. Bump `version` in **both** `.claude-plugin/plugin.json` and
the plugin entry in `.claude-plugin/marketplace.json`, then tag the release
(`claude plugin tag .` validates that the two agree). Consumers pick up new
versions via `claude plugin update`.

## Security model

- **Least-privilege tool surfaces:** the explorer has no Bash/Edit/Write; the
  verifier has no Edit/Write and is instructed never to mutate state via Bash.
- **No destructive Git:** no shipped script invokes git at all; agents are
  forbidden from committing, pushing, deploying, or destructive Git operations.
- **State isolation:** hook state lives outside the repository, keyed by
  session id, written atomically, with all paths quoted.
- **Fail-open hooks:** a parse failure or missing dependency (jq/python3) never
  bricks a session; hooks exit 0 rather than guess.
- **Loop safety:** the Stop hook honors `stop_hook_active` and additionally caps
  itself at 2 blocks per validation cycle.
- **Honesty over green:** a truthful BLOCKED report is always permitted; the
  gate blocks only unvalidated *success* claims.

## Known limitation

Model-directed delegation is **not an absolute guarantee**. Agent descriptions,
the skill, and CLAUDE.md snippets strongly bias Fable toward the workflow, but a
model can still choose to edit directly or skip an agent. The hooks therefore
enforce what can be enforced deterministically — *material edit ⇒ recorded
validation before completion* — regardless of which agent (or the main session)
did the editing. Verification-by-subagent is policy; the validation gate is
mechanism.
