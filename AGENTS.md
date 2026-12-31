# Drips

CI platform consisting of an Elixir + Phoenix + Ash control plane and a Blood runner.

## Workflow

- Implement every ticket on a separate branch in a dedicated git worktree created with `scripts/new-worktree.sh <branch-name> [base-ref]` (pre-warms `control-plane/deps` and `_build` and configures `.githooks`).
- Open a pull request after the final review and fixes, unless stated otherwise.
- During parallel reviews (`/code-review` + `/ponytail-review`), keep reviewers static on the diff once `mix check` has passed; do not run `mix test` concurrently across multiple subagents in the same worktree.
- Commit and push documentation updates made after a grilling session directly to `main`.

## Coding standards

- Repository-wide standards (commit messages, hooks): see `CODING_STANDARDS.md`.
- Control plane standards (Elixir / Ash / testing): see `control-plane/CODING_STANDARDS.md`.

## Subprojects

- **`control-plane/`** (Elixir + Phoenix + Ash): see `control-plane/AGENTS.md` for Phoenix, Elixir, Ash, and UI guidelines.
- **`runner/`** (Blood): see `runner/AGENTS.md` for Blood commands and conventions.

## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues (`jkoestinger/drips`) via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Multi-context layout (`GLOSSARY-MAP.md` at the repo root, per-context `GLOSSARY.md` and `docs/adr/` under `control-plane/` and `runner/`, and root `docs/adr/` for system-wide decisions). See `docs/agents/domain.md`.
