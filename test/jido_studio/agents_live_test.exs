defmodule JidoStudio.AgentsLiveTest do
  use JidoStudio.ConnCase, async: true

  alias JidoStudio.Test.{Counter, SlowAgent, StartingAgent}

  @runtime JidoStudio.TestJido.Agents
  @list_path "/operations/agents-runtime/agents"

  setup do
    start_supervised!({Jido, name: @runtime}, id: @runtime)
    :ok
  end

  test "loads resident agents and opens an exact instance ID inside the host mount", %{conn: conn} do
    id = "team/agent+100%?#"
    start_agent!(@runtime, review_definition(), id, "review")
    start_agent!(@runtime, review_definition(), "private-instance", "private")

    scope = %{"runtime" => "ignored", "node" => "ignored"}
    path = @list_path <> "?" <> URI.encode_query(scope)
    response = get(conn, path)
    assert html_response(response, 200) =~ "Loading instances"

    assert {:ok, view, _html} = live(response)
    render_async(view)

    detail = @list_path <> "/team%2Fagent%2B100%25%3F%23?" <> URI.encode_query(scope)
    assert has_element?(view, "a[href='#{detail}']", id)
    refute has_element?(view, "#studio-agents-host-action")
    assert has_element?(view, "#studio-agent-list .studio-card-header p", "1 instance")
    refute has_element?(view, "#studio-agent-list a", "private-instance")

    assert {:ok, detail_view, _html} = live(conn, detail)
    html = render_async(detail_view)
    assert has_element?(detail_view, "h1", id)
    assert has_element?(detail_view, "#studio-agent-status dd", "Idle")
    assert has_element?(detail_view, "#studio-agent-snapshot h3", "Review counter")
    assert has_element?(detail_view, "#studio-agent-snapshot dt", "Agent revision")
    refute html =~ "fixture-state-value"
    assert has_element?(detail_view, "#studio-navigation a[aria-current=page]", "Agents")
    assert has_element?(detail_view, "nav[aria-label='Agent breadcrumb'] a[href='#{path}']")

    legacy_path = @list_path <> "/instance?" <> URI.encode_query(Map.put(scope, "id", id))
    assert {:error, {:redirect, %{to: ^detail}}} = live(conn, legacy_path)
  end

  test "counts several instances and shows host links on the list and detail pages", %{
    conn: conn
  } do
    start_agent!(@runtime, review_definition(), "one", "review")
    start_agent!(@runtime, review_definition(), "two", "review")
    conn = init_test_session(conn, studio_test_host_links: true)

    assert {:ok, view, _html} = live(conn, @list_path)
    render_async(view)
    assert has_element?(view, "#studio-agent-list .studio-card-header p", "2 instances")
    assert has_element?(view, "#studio-agents-definition[href='/definition']", "Definition")
    assert has_element?(view, "#studio-agents-host-action[action='/start'] button", "Start")

    assert {:ok, detail, _html} = live(conn, @list_path <> "/one")
    render_async(detail)
    assert has_element?(detail, "#studio-definition-link[href='/definition']")
  end

  test "keeps dot segments and literal escape prefixes distinct in agent URLs", %{conn: conn} do
    for {id, segment} <- [{".", "~."}, {"..", "~.."}, {"~.", "~~."}] do
      start_agent!(@runtime, review_definition(), id, "review")
      assert {:ok, view, _html} = live(conn, @list_path <> "/" <> segment)
      render_async(view)
      assert has_element?(view, "h1", id)
      assert has_element?(view, "#studio-agent-snapshot h3", "Review counter")

      assert has_element?(
               view,
               "#studio-turn-history-link[href='#{@list_path}/#{segment}/turns']"
             )
    end
  end

  test "distinguishes a stopped runtime from an empty partition and retries without a reload",
       %{conn: conn} do
    stop_supervised!(@runtime)
    assert {:ok, view, _html} = live(conn, @list_path)
    assert render_async(view) =~ "Studio could not reach the configured Jido runtime."

    start_supervised!({Jido, name: @runtime}, id: @runtime)
    view |> element("#studio-agent-list-retry") |> render_click()
    assert render_async(view) =~ "No resident instances"

    start_agent!(@runtime, review_definition(), "new-agent", "review")
    view |> element("#studio-refresh-agents") |> render_click()
    assert render_async(view) =~ "new-agent"

    assert :ok = Jido.stop_agent(@runtime, "new-agent", partition: "review")
    view |> element("#studio-refresh-agents") |> render_click()
    assert render_async(view) =~ "No resident instances"
  end

  test "shows a missing runtime without a retry and ignores unknown reload panels", %{conn: conn} do
    assert {:ok, view, _html} = live(conn, "/operations/inspect/agents/anything")
    render_async(view)
    assert has_element?(view, "#studio-agent-status", "must connect a Jido runtime")
    refute has_element?(view, "#studio-agent-status-retry")

    render_click(view, "reload", %{"panel" => "unknown"})
    render_click(view, "send_signal", %{})
    assert has_element?(view, "#studio-agent-snapshot", "must connect a Jido runtime")
  end

  test "keeps status visible while a starting agent's snapshot fails and retries that panel",
       %{conn: conn} do
    Process.register(self(), StartingAgent)
    pid = start_agent!(@runtime, StartingAgent, "starting", "review")
    assert_receive {:agent_starting, boot}, 2_000

    response = get(conn, @list_path <> "/starting")
    document = response |> html_response(200) |> LazyHTML.from_fragment()

    assert LazyHTML.query(document, "#studio-agent-status .studio-read-loading")
           |> LazyHTML.text() =~ "Loading runtime status"

    assert {:ok, view, _html} = live(response)
    assert render_async(view) =~ "The instance is still starting."
    assert has_element?(view, "#studio-agent-status dd", "Activating")

    send(boot, :finish_start)
    assert :ok = Jido.AgentServer.await_ready(pid)

    view |> element("#studio-agent-snapshot-retry") |> render_click()
    assert render_async(view) =~ "Starting counter"
    refute has_element?(view, "#studio-agent-snapshot-retry")

    render_click(view, "reload", %{"panel" => "status"})
    render_async(view)
    view |> element("#studio-refresh-instance") |> render_click()
    render_async(view)
    assert has_element?(view, "#studio-agent-status dd", "Active")
  end

  test "reports an instance that is not resident in the mounted partition", %{conn: conn} do
    start_agent!(@runtime, review_definition(), "private-instance", "private")

    assert {:ok, view, _html} = live(conn, @list_path <> "/private-instance?partition=private")
    assert render_async(view) =~ "This instance is no longer resident in this partition."
    refute has_element?(view, "#studio-agent-snapshot h3")
  end

  test "explains a read timeout in each panel", %{conn: conn} do
    pid = start_agent!(@runtime, review_definition(), "busy", "review")
    :ok = :sys.suspend(pid)
    on_exit(fn -> Process.alive?(pid) && :sys.resume(pid) end)

    assert {:ok, view, _html} = live(conn, @list_path <> "/busy")
    render_async(view, 3_000)
    assert has_element?(view, "#studio-agent-status", "The instance took too long to respond.")
    assert has_element?(view, "#studio-agent-snapshot", "The instance took too long to respond.")
  end

  test "keeps the IDs of a timed-out signal and waits for Refresh before another send", %{
    conn: conn
  } do
    Process.register(self(), SlowAgent)
    pid = start_agent!(@runtime, SlowAgent, "slow", "review")
    conn = init_test_session(conn, studio_test_access: "allowed")
    test = self()
    handler = {__MODULE__, make_ref()}
    settled = [:jido, :agent_server, :turn, :settled]

    :telemetry.attach(
      handler,
      settled,
      fn _e, _m, meta, _c -> send(test, {:settled, meta}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert {:ok, view, _html} = live(conn, @list_path <> "/slow")
    render_async(view)
    render_click(view, "send_signal", %{"type" => "test.slow.run"})
    assert_receive {:slow_run, run}, 2_000

    # The 10 ms turn call times out while the action is held, then the panels reload.
    render_async(view, 2_000)
    assert has_element?(view, ".studio-notice", "may still commit this turn")
    notice = facts(view, ".studio-notice")
    assert has_element?(view, "#studio-agent-turn-history[href='#{@list_path}/slow/turns']")
    assert has_element?(view, "#studio-agent-signal-actions button[disabled]", "Run slowly")

    render_click(view, "send_signal", %{"type" => "test.slow.run"})
    render_async(view, 2_000)
    assert has_element?(view, ".studio-notice", "may still commit this turn")

    # The first turn still commits once, under the signal and trace IDs Studio showed.
    send(run, :finish_run)
    signal_id = notice["Signal ID"]
    trace_id = notice["Trace ID"]
    assert_receive {:settled, %{signal_id: ^signal_id, trace_id: ^trace_id}}, 2_000

    # The ignored second send never reached the agent.
    assert %{queue_depth: 0, active_turn_id: nil} = Jido.AgentServer.status(pid)
    assert %{agent: %{state: %{count: 1}}} = Jido.AgentServer.snapshot(pid)
    refute_received {:slow_run, _run}

    view |> element("#studio-refresh-instance") |> render_click()
    render_async(view)
    refute has_element?(view, ".studio-notice")
    refute has_element?(view, "#studio-agent-signal-actions button[disabled]")
  end

  describe "signals" do
    setup %{conn: conn} do
      pid = start_agent!(@runtime, Counter, "counter", "review")
      {:ok, pid: pid, allowed: init_test_session(conn, studio_test_access: "allowed")}
    end

    test "sends a typed signal and displays the committed turn and its trace", %{
      allowed: conn,
      pid: pid
    } do
      assert {:ok, view, _html} = live(conn, @list_path <> "/counter")
      render_async(view)
      assert has_element?(view, "#studio-agent-signal-actions button", "Increment counter")
      assert has_element?(view, "#studio-agent-signal-actions pre", "%{amount: 1}")
      assert has_element?(view, "#studio-agent-signal-actions dd", "Default 1")

      render_click(view, "send_signal", %{"type" => "test.counter.unknown"})
      refute has_element?(view, "#studio-agent-turn")

      render_click(view, "send_signal", %{"type" => "test.counter.increment", "amount" => 8})
      render_async(view, 2_000)
      assert has_element?(view, "#studio-agent-turn dd", "Committed")
      assert has_element?(view, "#studio-agent-turn dd", "test.counter.updated")
      assert facts(view, "#studio-agent-turn")["Count"] == "1"
      assert facts(view, "#studio-agent-turn")["Agent revision"] == "1"
      assert has_element?(view, "#studio-agent-trace li", "Turn started")
      assert has_element?(view, "#studio-agent-trace li", "Action finished")
      assert has_element?(view, "#studio-agent-trace li", "State committed")
      assert has_element?(view, "#studio-agent-trace li", "Turn settled")

      # Completing the signal starts a second round of async panel reads.
      render_async(view, 2_000)
      assert facts(view, "#studio-agent-snapshot")["Agent revision"] == "1"
      assert %{agent: %{state: %{count: 1}}, agent_revision: 1} = Jido.AgentServer.snapshot(pid)
    end

    test "reports a signal the instance can no longer accept", %{allowed: conn, pid: pid} do
      assert {:ok, view, _html} = live(conn, @list_path <> "/counter")
      render_async(view)

      assert :ok = Jido.stop_agent(@runtime, pid)
      render_click(view, "send_signal", %{"type" => "test.counter.increment"})
      render_async(view, 2_000)
      assert has_element?(view, ".studio-notice", "Return to the agent list")
      render_async(view, 2_000)
      assert has_element?(view, "#studio-agent-snapshot", "no longer resident in this partition")
      refute has_element?(view, "#studio-agent-signal-actions")
    end

    @tag requirement: "read-only access cannot send signals"
    test "a read-only mount cannot send the same signal", %{conn: conn, pid: pid} do
      assert {:ok, view, _html} = live(conn, @list_path <> "/counter")
      render_async(view)
      refute has_element?(view, "#studio-agent-signal-actions")
      render_click(view, "send_signal", %{"type" => "test.counter.increment"})
      refute has_element?(view, "#studio-agent-turn")
      assert %{agent: %{state: %{count: 0}}} = Jido.AgentServer.snapshot(pid)
    end
  end

  defp facts(view, selector) do
    document = view |> element(selector) |> render() |> LazyHTML.from_fragment()
    terms = document |> LazyHTML.query("dt") |> Enum.map(&LazyHTML.text/1)

    values =
      document |> LazyHTML.query("dd") |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))

    terms |> Enum.map(&String.trim/1) |> Enum.zip(values) |> Map.new()
  end
end
