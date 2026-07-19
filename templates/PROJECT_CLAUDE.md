# CLAUDE.md — <PROJECT_NAME>

<!--
Project-specific instructions for Claude Code.
The general orchestration workflow comes from the fable-orchestration plugin —
do NOT restate it here. Fill in only what is specific to this repository.
-->

## Project purpose

<What this project does, who uses it, and what "working" means. 2-4 sentences.>

## Architecture

<High-level structure: major modules/services, where they live, how they talk to
each other. Link to deeper docs rather than duplicating them.>

## Important commands

<!-- These are what the implementer and verifier agents will run. Be exact. -->

- Build: `<command>`
- Test (full): `<command>`
- Test (single file/case): `<command>`
- Type check: `<command>`
- Lint / format: `<command>`
- Run locally: `<command>`

## Acceptance and quality gates

<What must be true before any change is considered done here, beyond the plugin's
generic gate: required coverage, mandatory checks, review rules, performance
budgets.>

## Protected boundaries

<Files, directories, or systems agents must never modify without an explicit
human decision: generated code, vendored deps, migration history, secrets,
release configuration.>

## Domain-specific conventions

<Naming, layering, error-handling, i18n, API versioning — the conventions a
correct-looking change could still violate.>

## Deployment restrictions

<How this project is deployed and what agents must never do: no direct deploys,
no production credentials, no infra changes outside <path>, etc.>
