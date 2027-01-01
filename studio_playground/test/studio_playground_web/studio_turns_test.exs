defmodule StudioPlaygroundWeb.StudioTurnsTest do
  use StudioPlaygroundWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias StudioPlayground.DemoCounter
  alias StudioPlayground.DemoCounter.Increment
  alias StudioPlaygroundWeb.{Endpoint, StudioHostRouter}

  @runtime StudioPlayground.AgentsTestRuntime
  @id "history-agent"
  @path "/operations/readonly/agents/#{@id}/turns"

  test "shows and selects real settled turns from the host partition", %{conn: conn} do
    start_supervised!({Jido, name: @runtime})
    worker = start_counter!("review")
    other_worker = start_counter!("private")

    assert {:ok, view, _html} = conn |> host_get(@path) |> live()
    render_async(view)
    assert has_element?(view, "#studio-turn-list .studio-empty", "No turns recorded")

    assert {:ok, %{turn_id: committed_id, status: :committed}} =
             Jido.AgentServer.call(worker, Increment.new!(%{amount: 2}))

    invalid = Jido.Signal.new!("demo.counter.missing", %{}, source: "/test")

    assert {:ok, %{turn_id: failed_id, status: :failed}} = Jido.AgentServer.call(worker, invalid)

    assert {:ok, %{turn_id: other_id, status: :committed}} =
             Jido.AgentServer.call(other_worker, Increment.new!(%{amount: 3}))

    view |> element("#studio-refresh-turns") |> render_click()
    render_async(view)

    assert has_element?(view, "#studio-turn-rows tr:first-child a code", failed_id)
    assert has_element?(view, "#studio-turn-rows tr:first-child td", "Failed")
    assert has_element?(view, "#studio-turn-rows tr:nth-child(2) a code", committed_id)
    assert has_element?(view, "#studio-turn-rows tr:nth-child(2) td", "Committed")
    refute has_element?(view, "#studio-turn-rows a code", other_id)

    view |> element("#studio-turn-rows tr:nth-child(2) a") |> render_click()
    assert_patch(view, @path <> "?turn=" <> committed_id)
    assert has_element?(view, "#studio-history-turn dd code", committed_id)
    assert has_element?(view, "#studio-history-turn dd code", "demo.counter.increment")

    assert {:ok, reloaded, _html} = conn |> host_get(@path <> "?turn=" <> failed_id) |> live()
    render_async(reloaded)
    assert has_element?(reloaded, "#studio-history-turn dd code", failed_id)
    assert has_element?(reloaded, "#studio-history-turn dd", "Evaluate")
    assert has_element?(reloaded, "#studio-history-turn dd", "No")

    url = @path <> "?turn=" <> other_id <> "&partition=private"
    assert {:ok, crossed, _html} = conn |> host_get(url) |> live()
    render_async(crossed)
    assert has_element?(crossed, ".studio-notice", "Selected turn unavailable")
    refute has_element?(crossed, "#studio-history-turn")
  end

  test "applies the host authorization before opening a history link", %{conn: conn} do
    response =
      conn
      |> init_test_session(studio_test_access: "forbidden")
      |> host_get("/operations/inspect/agents/history-agent/turns")

    assert redirected_to(response) == "/login"
  end

  @attempt_event [:jido, :ai, :model, :context_explanation]

  test "compares two Core attempts from the selected Turn and keeps the authorized partition", %{
    conn: conn
  } do
    start_supervised!({Jido, name: @runtime})
    worker = start_counter!("review")
    private = start_counter!("private")
    reports = fixture()
    attach_reports(%{worker => reports, private => [Map.put(hd(reports), :thread_rev, 777_777)]})

    turn = increment!(worker)
    other = increment!(private)
    assert {:ok, view, _} = conn |> host_get(@path <> "?turn=" <> turn) |> live()
    render_async(view)
    assert has_element?(view, "#studio-context-attempt-1", "Client invoked")
    assert has_element?(view, "#studio-context-attempt-1", "Thread revision 11")
    assert has_element?(view, "#studio-context-attempt-1", "10 messages")
    assert has_element?(view, "#studio-context-attempt-1", "Tool")
    assert has_element?(view, "#studio-context-attempt-1", "3121")
    assert has_element?(view, "#studio-context-attempt-1", "1631")
    assert has_element?(view, "#studio-context-attempt-1", "react-context")
    assert has_element?(view, "#studio-context-attempt-1-entry-4", "Shortened")
    assert has_element?(view, "#studio-context-attempt-1-entry-0", "Request did not complete")
    refute has_element?(view, "#studio-context-attempt-2")

    patch = view |> element("#studio-context-compare-2") |> render_click()
    assert has_element?(view, "#studio-context-attempt-1")
    assert has_element?(view, "#studio-context-attempt-2", "Prepared")
    assert has_element?(view, "#studio-context-attempt-2", "Client was not invoked")
    assert has_element?(view, "#studio-context-attempt-2", "Model call limit")
    refute has_element?(view, "#studio-model-context", "777777")

    for secret <- [
          "hidden-prompt",
          "hidden-arguments",
          "hidden-output",
          "hidden-state",
          "hidden-id"
        ] do
      refute patch =~ secret
      refute render(view) =~ secret
    end

    view |> element("#studio-context-show-2") |> render_click()
    assert has_element?(view, "#studio-context-attempt-2")
    refute has_element?(view, "#studio-context-attempt-1")

    assert {:ok, crossed, _} =
             conn |> host_get(@path <> "?turn=#{other}&partition=private&attempt=1") |> live()

    render_async(crossed)
    refute has_element?(crossed, "#studio-model-context")
    assert has_element?(crossed, ".studio-notice", "Selected turn unavailable")
  end

  test "distinguishes missing reports, an empty context, truncation and eviction", %{conn: conn} do
    start_supervised!({Jido, name: @runtime})
    worker = start_counter!("review")
    private = start_counter!("private")
    missing = increment!(worker)
    [first, second] = fixture()
    summary = %{messages: 0, bytes_by_role: %{}}
    empty = %{first | entries: [], entry_count: 0, projected: summary, prepared: summary}
    truncated = %{second | entries: Enum.take(second.entries, 1), truncated: true}
    attach_reports(%{worker => [empty, %{first | version: 2}, truncated]})
    id = increment!(worker)

    assert {:ok, view, _} = conn |> host_get(@path <> "?turn=" <> missing) |> live()
    render_async(view)
    assert has_element?(view, "#studio-context-missing")
    refute has_element?(view, "#studio-context-empty-1")

    view |> element("#studio-turn-rows tr:first-child a") |> render_click()
    render_async(view)
    assert has_element?(view, "#studio-context-empty-1")
    assert has_element?(view, "#studio-context-rejected")
    view |> element("#studio-context-show-2") |> render_click()
    assert has_element?(view, "#studio-context-truncated-2", "1 of 10")

    for _ <- 1..64, do: increment!(private)
    view |> element("#studio-refresh-turns") |> render_click()
    render_async(view)
    assert has_element?(view, "#studio-history-turn", id)
    assert has_element?(view, "#studio-context-expired")
    refute has_element?(view, "#studio-context-entries-2")
  end

  defp increment!(worker) do
    assert {:ok, %{turn_id: id, status: :committed}} =
             Jido.AgentServer.call(worker, Increment.new!(%{amount: 1}))

    id
  end

  defp attach_reports(by_worker) do
    handler = make_ref()

    :ok =
      :telemetry.attach(
        handler,
        [:jido, :agent_server, :turn, :stop],
        &__MODULE__.emit/4,
        by_worker
      )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  # Use a real AgentServer span on beta.3, which predates the optional event.
  def emit(_, _, meta, by_worker) do
    for report <- Map.get(by_worker, self(), []) do
      noisy =
        Map.merge(report, %{
          prompt: "hidden-prompt",
          arguments: "hidden-arguments",
          result: "hidden-output"
        })

      noisy =
        Map.update!(noisy, :entries, &Enum.map(&1, fn e -> Map.put(e, :refs, "hidden-id") end))

      event = Map.merge(meta, %{explanation: noisy, agent_state: "hidden-state"})
      :telemetry.execute(@attempt_event, %{count: 1}, event)
    end

    :ok
  end

  # The version 1 reports were emitted by Jido's CallModel with a scripted
  # timeout, one shared call permit and a successful read followed by denial.
  defp fixture do
    "../fixtures/context_explanations_v1.json"
    |> Path.expand(__DIR__)
    |> File.read!()
    |> Jason.decode!()
    |> restore()
  end

  @fields ~w(version prepared messages bytes_by_role system user assistant tool details request_id stage
             operations name changed run_id truncated entries reason state seq role change before_bytes
             after_bytes budget projected entry_count client_invoked request_digest thread_rev model_attempt
             model_attempt_id model_call invoked complete request_not_completed excluded included unchanged
             shortened model_calls)a
  @atoms Map.new(@fields, &{Atom.to_string(&1), &1})
  defp restore(map) when is_map(map),
    do: Map.new(map, fn {key, value} -> {Map.fetch!(@atoms, key), restore(value)} end)

  defp restore(items) when is_list(items), do: Enum.map(items, &restore/1)
  defp restore(value), do: Map.get(@atoms, value, value)

  defp start_counter!(partition) do
    assert {:ok, worker} = Jido.start_agent(@runtime, DemoCounter, id: @id, partition: partition)
    worker
  end

  defp host_get(conn, path) do
    conn
    |> init_test_session(%{})
    |> put_private(:phoenix_endpoint, Endpoint)
    |> dispatch(StudioHostRouter, :get, path)
  end
end
