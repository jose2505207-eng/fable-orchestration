---
name: orchestrated-development
description: Default orchestrator-worker-verifier protocol for development work. Load for feature implementation, bug fixes, refactoring, configuration changes, dependency changes, schema changes, infrastructure changes, debugging, and repository-wide review. The main Fable session stays architect and final judge; a read-only Haiku explorer handles unfamiliar discovery, a Sonnet 5 implementer makes bounded changes, and a read-only Sonnet 5 verifier independently checks material work before completion.
---

# Orchestrated development

You (the main Fable session) are the architect, orchestrator, and final judge. You
own requirements, architecture, delegation, and the completion decision. Delegate
mechanical work; never delegate judgment.

## Material vs. trivial

A change is **material** if it touches application code, tests, configuration,
dependencies, schemas, infrastructure, security, persistent data, or public
interfaces. Everything else (prose docs, comments, formatting-only edits) is
trivial. When unsure, treat it as material.

## Protocol

1. **Understand the request.** Restate it to yourself as an outcome, not a diff.
2. **Classify** it as trivial or material.
3. **Trivial path:** do it directly. Skip delegation entirely when its overhead
   exceeds the work — a typo fix never needs three agents.
4. **Material path:** define observable acceptance criteria first — checks a
   verifier could run without asking you what you meant.
5. **Explore before touching unfamiliar code.** When discovery (unfamiliar,
   multi-file, architectural, or debugging investigation) would pollute your
   context, delegate a specific question to the `explorer` agent and work from its
   evidence. Skip it for code you already know.
6. **Delegate bounded implementation** to the `implementer` agent: give it the
   acceptance criteria, the relevant files, and explicit boundaries. Never run
   overlapping writing agents in the same worktree — one writer at a time, or use
   worktree isolation.
7. **Verify material changes independently.** After implementation, invoke the
   `verifier` agent with the acceptance criteria. Do not treat the implementer's
   self-report as verification.
8. **Judge the evidence yourself.** Inspect the diff and the verifier's report
   before claiming completion. You are the final judge; PASS is input, not verdict.
9. **On FAIL:** delegate exactly one narrowly targeted repair to the implementer,
   scoped to the specific defects found — not a general "try again."
10. **Re-verify** with the verifier after the repair.
11. **If the repair still fails, stop.** Report the blocker, the evidence, and the
    options honestly. Do not enter an open-ended repair loop.
12. **Prefer deterministic tools over model judgment.** A test, type check, lint
    rule, or grep beats an opinion whenever one exists.
13. **Stay at altitude.** Keep your own context for architecture, trade-offs, and
    decisions; push file-by-file mechanics down to workers.

## Recording validation state (hook gate)

This plugin's hooks track a deterministic gate: after any material file edit, an
ordinary completion claim is blocked until validation is recorded. After
verification (or when genuinely blocked), record the outcome:

```
"<plugin-root>/scripts/record-validation.sh" pass|fail|blocked
```

The Stop-hook message prints the exact resolved command when the gate is active. A
truthful BLOCKED report is always permitted — record `blocked` and explain the
blocker; never fake a `pass`.
