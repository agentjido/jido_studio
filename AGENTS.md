# AGENTS.md - Jido Studio

## Project overview

Jido Studio is an embeddable Phoenix LiveView dashboard. On `main`, it provides a mount macro, layout, overview, agent inspection, turn history and definition components for Jido v3. The host provides the root layout and LiveView client. The integration target is `studio_playground/`.

The Jido v2 implementation is kept on the `v2.x` branch.

Use `lib/` and `test/` for the current Studio code. Use `lib_old/` and
`test_old/` as references for the previous implementation. Mix does not
compile or run the archived files.

## Common commands

- `mix test`
- `mix compile --warnings-as-errors`
- `mix format --check-formatted`
- `mix credo --min-priority higher`
- `mix docs`
- Run `mix precommit` from `studio_playground/` to check the mounted app.

## Code Style

- Follow standard Elixir conventions
- Use `@moduledoc` for public modules
- Use `@doc` and `@spec` for public functions
- Handle missing Jido infrastructure gracefully
- Use HEEx templates for all rendering

## Git Commit Guidelines

- Use conventional commit format: `type(scope): description`
- Do not modify `CHANGELOG.md`; release notes are generated from Git history during release, so keep changes focused on proper Conventional Commits.
- Never add "ampcode" as a contributor
