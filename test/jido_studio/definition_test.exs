defmodule JidoStudio.DefinitionTest do
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias JidoStudio.{DefinitionComponents, DefinitionGraph, DefinitionSnapshot}
  alias JidoStudio.Test.{Counter, ReviewAgent, ReviewFlow}

  # The playground renders the same compiled snapshot of a larger agent.
  @goliath "../../studio_playground/priv/definitions/goliath.json"
           |> Path.expand(__DIR__)
           |> File.read!()
           |> Jason.decode!()

  describe "snapshot from a compiled Jido agent and flow" do
    setup do
      visual_map = %{
        root: ReviewAgent,
        agents: %{
          ReviewAgent => Jido.Agent.definition(ReviewAgent),
          Counter => Jido.Agent.definition(Counter)
        },
        flows: %{ReviewFlow => ReviewFlow.flow()}
      }

      graphs = %{
        ReviewFlow => %{
          levels: %{"load" => 0, "checks" => 1, "route" => 1},
          dependencies: %{"checks" => ["load"], "route" => ["load"]}
        }
      }

      {:ok, snapshot: DefinitionSnapshot.from_visual_map(visual_map, graphs)}
    end

    test "projects routes, flow components and references as display data", %{
      snapshot: snapshot
    } do
      assert %{"name" => "Review agent", "source" => "/jido-studio-test/review"} = snapshot
      assert snapshot["initial_state"] == [%{"name" => "count", "value" => "0"}]

      assert [route] = snapshot["routes"]

      assert route == %{
               "signal" => "test.counter.increment",
               "handler" => %{"kind" => "flow", "target" => "JidoStudio.Test.ReviewFlow"},
               "defaults" => [],
               "state" => "output",
               "reply" => %{"signal" => "test.review.done", "from" => "output"}
             }

      assert [member] = snapshot["topology"]["members"]

      assert %{"name" => "counters", "definition" => "JidoStudio.Test.Counter", "count" => 2} =
               member

      assert [%{"signal" => "test.counter.increment", "reply" => %{"from" => "output"}}] =
               member["routes"]

      assert snapshot["topology"]["connections"] == [
               %{
                 "signal" => "test.counter.increment",
                 "from" => %{"kind" => "agent", "name" => "root"},
                 "to" => %{"kind" => "agent", "name" => "counters"},
                 "delivery" => "broadcast"
               }
             ]

      flow = snapshot["flows"]["JidoStudio.Test.ReviewFlow"]
      components = Map.new(flow["components"], &{&1["name"], &1})

      assert %{"level" => 1, "needs" => ["load"], "kind" => "parallel"} = components["checks"]
      assert Enum.map(components["checks"]["options"], & &1["name"]) == ["first", "second"]

      assert [large, fallback] = components["route"]["options"]
      assert large["condition"] == "load.result.count > 5"
      assert %{"name" => "otherwise", "condition" => nil} = fallback
      assert fallback["inputs"] == [%{"name" => "amount", "value" => "2"}]

      assert %{"value" => "load.result.count", "reference" => %{"component" => "load"}} =
               hd(components["checks"]["options"])["inputs"] |> hd()
    end

    test "builds a flow graph whose edges follow declared dependencies", %{snapshot: snapshot} do
      route = hd(snapshot["routes"])
      graph = DefinitionGraph.build(snapshot, route, "route", nil)

      assert graph.key == "route:test.counter.increment"
      labels = MapSet.new(graph.edges, & &1.label)
      assert MapSet.subset?(MapSet.new(["Flow entry", "Dependency"]), labels)
      [input | _] = Enum.map(graph.columns, &hd/1)

      entry_targets = for edge <- graph.edges, edge.from == input.id, do: edge.to
      dependency_sources = for edge <- graph.edges, edge.label == "Dependency", do: edge.from

      assert Enum.any?(entry_targets, &String.contains?(&1, "load"))
      refute Enum.any?(entry_targets, &String.contains?(&1, "checks"))
      assert Enum.all?(dependency_sources, &String.contains?(&1, "load"))
    end

    test "omits function values instead of exposing their definitions" do
      definition = Map.put(Jido.Agent.definition(Counter), :initial_state, %{transform: & &1})
      visual_map = %{root: Counter, agents: %{Counter => definition}, flows: %{}}

      assert DefinitionSnapshot.from_visual_map(visual_map)["initial_state"] == [
               %{"name" => "transform", "value" => "Function"}
             ]
    end

    test "builds an action graph for a route without a flow" do
      counter = %{root: Counter, agents: %{Counter => Jido.Agent.definition(Counter)}, flows: %{}}
      snapshot = DefinitionSnapshot.from_visual_map(counter)
      graph = DefinitionGraph.build(snapshot, hd(snapshot["routes"]), "route", nil)

      assert graph.key == "route:test.counter.increment"
      assert Enum.any?(graph.edges)
    end
  end

  describe "rendered definition" do
    test "shows the routes view with the featured route and its inspector" do
      html = render_definition("routes", "goliath.review.requested")
      assert html =~ "Read-only definition"
      assert html =~ "Request review"
      assert html =~ "After 15 min"
      assert html =~ "Expand flow"
      assert html =~ "?view=canvas&amp;signal=goliath.review.requested"
    end

    test "shows the topology and resources views" do
      assert render_definition("topology", "goliath.evidence.collect") =~
               "4 members · 7 declared connections"

      html = render_definition("resources", "goliath.evidence.collect")

      for resource <- ["Chat", "Connect", "Harness", "Realms", "Memory"] do
        assert html =~ resource
      end
    end

    test "shows route and topology canvases with node and connection selection" do
      route = route("goliath.review.requested")
      graph = DefinitionGraph.build(@goliath, route, "route", nil)
      [node | _] = graph.nodes
      [edge | _] = graph.edges

      html = render_definition("canvas", route["signal"], graph, "route", {"node", node.id})
      assert html =~ "jido-definition-canvas"
      assert html =~ node.title

      html = render_definition("canvas", route["signal"], graph, "route", {"connection", edge.id})
      assert html =~ edge.label

      topology = DefinitionGraph.build(@goliath, route, "topology", nil)
      assert render_definition("canvas", route["signal"], topology, "topology", nil) =~ "Topology"
    end

    test "opens a nested flow reachable from the selected route" do
      route = route("goliath.review.requested")
      graph = DefinitionGraph.build(@goliath, route, "route", nil)
      assert nested = Enum.find_value(graph.nodes, & &1.open_flow)

      nested_graph = DefinitionGraph.build(@goliath, route, "route", nested)
      assert nested_graph.nested == nested
      assert nested_graph.key == "route:goliath.review.requested:" <> nested

      assert render_definition("canvas", route["signal"], nested_graph, "route", nil) =~
               "Back to route"
    end
  end

  describe "definition frame for a host LiveView" do
    test "scopes Studio's styles and the canvas script around the definition" do
      assigns = %{nonce: "host-nonce"}

      html =
        rendered_to_string(~H"""
        <DefinitionComponents.frame nonce={@nonce}>
          <p id="host-content">Definition</p>
        </DefinitionComponents.frame>
        """)

      document = LazyHTML.from_fragment(html)
      [style] = document |> LazyHTML.query("#studio-shell > style") |> Enum.to_list()
      [script] = document |> LazyHTML.query("#studio-shell > script") |> Enum.to_list()

      assert LazyHTML.attribute(style, "nonce") == ["host-nonce"]
      assert LazyHTML.attribute(script, "nonce") == ["host-nonce"]
      assert LazyHTML.text(style) =~ "#studio-definition {"
      assert LazyHTML.text(style) =~ "#studio-shell.studio-definition-frame {"
      assert LazyHTML.text(script) =~ ~s(customElements.define("jido-definition-canvas")
      # The shell script needs Studio's sidebar, which a host page lacks.
      refute LazyHTML.text(script) =~ "studio-sidebar-toggle"
      assert html =~ ~s(<div id="studio-main">)
      assert html =~ ~s(<p id="host-content">Definition</p>)
    end

    test "uses separate style and script nonces" do
      assigns = %{}

      html =
        rendered_to_string(~H"""
        <DefinitionComponents.frame nonce="both" style_nonce="style" script_nonce="script">
          Definition
        </DefinitionComponents.frame>
        """)

      assert html =~ ~s(<style id="studio-shell-styles" nonce="style">)
      assert html =~ ~s(<script id="studio-definition-script" nonce="script">)
    end
  end

  defp route(signal), do: Enum.find(@goliath["routes"], &(&1["signal"] == signal))

  defp render_definition(view, signal, graph \\ nil, mode \\ "route", selection \\ nil) do
    render_component(&DefinitionComponents.definition/1,
      definition: @goliath,
      route: route(signal),
      routes: @goliath["routes"],
      filter: Phoenix.Component.to_form(%{"query" => ""}, as: :signals),
      view: view,
      view_path: &"/definition?view=#{&1}&signal=#{signal}",
      signal_path: &"/definition?signal=#{&1}",
      canvas_graph: graph,
      canvas_mode: mode,
      canvas_selection: selection,
      canvas_path: fn mode, flow, signal ->
        "/definition?graph=#{mode}&flow=#{flow}&s=#{signal}"
      end
    )
  end
end
