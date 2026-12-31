# Drips

CI platform consisting of an Elixir + Phoenix + Ash control plane and a Blood runner.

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

Single-context layout (`GLOSSARY.md` and `docs/adr/` at the repo root). See `docs/agents/domain.md`.
