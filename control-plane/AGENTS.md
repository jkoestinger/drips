# Control Plane

Elixir + Phoenix 1.8 + Ash + AshPostgres + Oban application.

## Checks

- Run `mix check` after all changes (`compile --warnings-as-errors`, `deps.unlock --unused`, `format --check-formatted`, `credo --strict`, `ash.codegen --check`, `test`).
- `.githooks/pre-commit` runs `mix precommit` automatically on commit (without tests).
- Follow `CODING_STANDARDS.md` (control plane) and `../CODING_STANDARDS.md` (repo-wide).

## Conventions

- HTTP client: use `:req` (`Req`), never `:httpoison`, `:tesla`, or `:httpc`.
- Auth: `AshAuthentication` assigns `current_user` (not `current_scope`).
- Concurrency in tests: use `start_supervised!/1`, `Process.monitor/1`, and `:sys.get_state/1`; avoid `Process.sleep/1` and `Process.alive?/1`.
- Routing: `scope` blocks auto-prefix module aliases — never duplicate module prefixes or add extra aliases for route modules.

## References

- **UI, LiveViews, HEEx templates, CSS, JS, or LiveView tests**: read `docs/agents/phoenix-ui.md` before editing templates, components, assets, or LiveView modules.
- **Domain terminology**: see `GLOSSARY.md`.
- **Architectural decisions**: see `docs/adr/`.
