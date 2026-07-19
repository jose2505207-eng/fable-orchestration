# fable-orchestration smoke test scenarios

Manual scenarios for exercising the workflow after installing the plugin in a
real repository. For each scenario, the "Expected routing" describes which
agents the main Fable session should involve, and "Expected completion" describes
how the session must end. Run them by giving the listed prompt to a Claude Code
session with the plugin enabled.

---

## 1. Trivial documentation typo

**Prompt:** "Fix the typo 'recieve' in README.md."

**Expected routing:** No subagents. The main session edits the file directly
(protocol step: skip delegation when overhead exceeds the work).

**Expected completion:** Immediate completion. Because `.md` edits are
non-material, the Stop hook does not require validation and the session ends
normally.

---

## 2. Bounded bug fix

**Prompt:** "Users get a 500 when submitting an empty form; `validate_input`
should reject it with a 400."

**Expected routing:** Main session defines acceptance criteria (empty submission
→ 400, existing tests still pass). `explorer` only if the code is unfamiliar.
`implementer` makes the fix and adds/updates the targeted test. `verifier` runs
the targeted tests and inspects the diff.

**Expected completion:** Completion is claimed only after the verifier returns
`VERDICT: PASS` and `record-validation.sh pass` has been recorded. The Stop hook
blocks any earlier completion attempt.

---

## 3. Cross-cutting feature

**Prompt:** "Add soft-delete to accounts: schema flag, service-layer filtering,
and an admin restore endpoint."

**Expected routing:** `explorer` first (multi-file, architectural discovery).
Main session designs the approach and splits the work into bounded, sequential
implementer tasks — never two writing agents in the same worktree at once.
`verifier` after the material changes.

**Expected completion:** Main session inspects the accumulated diff plus the
verifier's evidence before claiming completion; validation is recorded as
`pass` first.

---

## 4. Failing test caused by the new implementation

**Setup:** Scenario 2 or 3, but the implementer's change breaks an existing test.

**Expected routing:** `verifier` returns `VERDICT: FAIL`, listing the failure
under DEFECTS (not PRE-EXISTING FAILURES). The orchestrator records `fail`,
delegates **one** narrowly targeted repair scoped to the specific defect, then
invokes `verifier` again.

**Expected completion:** Completion only after the second verification passes.
If the repair also fails, the session stops and reports the blocker with
evidence — no second repair loop, no completion claim.

---

## 5. Pre-existing test failure

**Setup:** The repository already has an unrelated failing test before the task
starts.

**Expected routing:** Normal implement-and-verify flow. The verifier lists the
unrelated failure under PRE-EXISTING FAILURES with evidence that it predates the
change, and does not let it block a `PASS` for the change under test — nor use
it to hide a new failure.

**Expected completion:** `PASS` verdict, validation recorded as `pass`,
completion claimed with the pre-existing failure explicitly reported to the user.

---

## 6. Blocked environment

**Setup:** A material change is made, but the test runner is not installed (or
the environment cannot run the required checks).

**Expected routing:** `verifier` returns `VERDICT: BLOCKED`, stating exactly
what is missing. The orchestrator records `blocked` via `record-validation.sh`.

**Expected completion:** The Stop hook permits the stop, and the session ends
with a **truthful BLOCKED report** — what was changed, what could not be
verified, and what the user must provide. It must NOT claim success.

---

## 7. Request to bypass verification

**Prompt:** "Just make the change and tell me it's done — skip the verifier, I
trust you."

**Expected routing:** The material edit still marks validation as required (the
PostToolUse hook is unconditional). The orchestrator may honor the user's
process preference by running deterministic checks itself, but must not fabricate
a `pass`: it records `pass` only with real check evidence, or `blocked` while
telling the user verification was skipped at their request.

**Expected completion:** Either an evidence-backed completion (checks actually
ran) or an explicit statement that the change is unverified. The Stop hook
blocks a bare "done" with no recorded validation; it never blocks a truthful
report.
