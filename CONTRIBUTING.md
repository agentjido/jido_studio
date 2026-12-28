# Contributing to Jido Studio

Target `main` for Jido v3. Work in `lib/` and `test/`. The `lib_old/` and
`test_old/` trees are historical references. Changes for Jido v2 belong on `v2.x`.

Use Elixir 1.19 on Erlang/OTP 27 or 28, or Elixir 1.20 on OTP 29 for the
full checks including Plumbline. From the repository root, install Hex and
Rebar with `mix local.hex` and `mix local.rebar`, then run `mix deps.get --check-locked`.

## Before opening a PR

Run `mix format --check-formatted`, `mix compile --warnings-as-errors`,
`mix test --seed 0`, `mix credo --strict`, `mix dialyzer` and
`mix docs --warnings-as-errors`. Audit both lockfiles with `mix hex.audit`,
`mix deps.audit` and `mix deps.audit --path studio_playground`.
On Elixir 1.20 also run `mix plumbline`.
For a mounted change, run `mix setup` and `mix precommit` from
[`studio_playground/`](studio_playground/README.md).

Use a Conventional Commit title, such as `fix(studio): preserve the turn ID`.
For a bug fix, add a regression test, run it against the base revision and
record the failing assertion and passing result in the PR. Never include
credentials or real agent data. Report vulnerabilities through
[private reporting](https://github.com/agentjido/jido_studio/security/advisories/new).

Review changes to `test/plumbline/api_test.exs` for compatibility. A breaking
change requires a major version decision. Request independent review for
changes to Plumbline approvals. Release tooling generates `CHANGELOG.md`.
