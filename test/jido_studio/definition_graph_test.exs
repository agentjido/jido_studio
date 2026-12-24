defmodule JidoStudio.DefinitionGraphTest do
  use ExUnit.Case, async: true

  alias JidoStudio.DefinitionGraph

  test "nested flow selection follows reachable paths and stops at cycles" do
    route = %{"signal" => "run", "handler" => %{"target" => "start"}}

    definition = %{
      "flows" => %{
        "start" => flow("start", ["loop"]),
        "loop" => flow("loop", ["start", "finish"]),
        "finish" => flow("finish", []),
        "other" => flow("other", [])
      }
    }

    assert %{nested: "finish", key: "route:run:finish"} =
             DefinitionGraph.build(definition, route, "route", "finish")

    assert %{key: "route:run"} = DefinitionGraph.build(definition, route, "route", "other")
  end

  defp flow(name, targets) do
    components =
      for target <- targets do
        %{
          "name" => target,
          "handler" => %{"kind" => "flow", "target" => target},
          "level" => 0,
          "needs" => []
        }
      end

    %{"name" => name, "components" => components, "output" => []}
  end
end
