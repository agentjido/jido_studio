# Compare the compiled candidate with the base contract, even if the PR edits both.
alias Plumbline.API

base = System.fetch_env!("BASE")
{project, 0} = System.cmd("git", ["show", "#{base}:mix.exs"])
[_, version] = Regex.run(~r/^\s*@version "([^"]+)"/m, project)

if Version.parse!(Mix.Project.config()[:version]).major <= Version.parse!(version).major do
  {source, 0} = System.cmd("git", ["show", "#{base}:test/plumbline/api_test.exs"])

  contracts =
    for {:public_api, _, [target, [do: block]]} <- Macro.prewalker(Code.string_to_quoted!(source)) do
      {API.module!(target), API.contract(block)}
    end

  if contracts == [], do: Mix.raise("No public API declarations found on the base branch")

  for {module, {expected, _}} <- contracts do
    case API.read(module) do
      actual when is_list(actual) ->
        if (removed = expected -- actual) != [] do
          Mix.raise("#{inspect(module)} changed without a major bump: #{inspect(removed)}")
        end

      _ ->
        Mix.raise("#{inspect(module)} is no longer public. A major bump is required.")
    end
  end
end
