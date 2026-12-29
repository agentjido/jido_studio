defmodule JidoStudio.TurnsLiveTest do
  use JidoStudio.ConnCase, async: true

  alias JidoStudio.Test.Counter
  alias JidoStudio.Test.Counter.Increment

  @runtime JidoStudio.TestJido.Turns
  @id "history-agent"
  @path "/operations/turns-runtime/agents/#{@id}/turns"

  test "shows and selects real settled turns from the host partition", %{conn: conn} do
    start_supervised!({Jido, name: @runtime})
    worker = start_agent!(@runtime, Counter, @id, "review")
    other_worker = start_agent!(@runtime, Counter, @id, "private")

    assert {:ok, view, _html} = live(conn, @path)
    render_async(view)
    assert has_element?(view, "#studio-turn-list .studio-empty", "No turns recorded")

    assert {:ok, %{turn_id: committed_id, status: :committed}} =
             Jido.AgentServer.call(worker, Increment.new!(%{amount: 2}))

    invalid = Jido.Signal.new!("test.counter.missing", %{}, source: "/test")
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
    assert has_element?(view, "#studio-history-turn dd code", "test.counter.increment")
    assert has_element?(view, "#studio-history-turn dd", "Yes")

    assert {:ok, reloaded, _html} = live(conn, @path <> "?turn=" <> failed_id)
    render_async(reloaded)
    assert has_element?(reloaded, "#studio-history-turn dd code", failed_id)
    assert has_element?(reloaded, "#studio-history-turn dd", "Evaluate")
    assert has_element?(reloaded, "#studio-history-turn dd", "No")

    assert {:ok, crossed, _html} =
             live(conn, @path <> "?turn=" <> other_id <> "&partition=private")

    render_async(crossed)
    assert has_element?(crossed, ".studio-notice", "Selected turn unavailable")
    refute has_element?(crossed, "#studio-history-turn")
  end

  test "explains why history is unavailable", %{conn: conn} do
    assert {:ok, view, _html} = live(conn, @path)
    assert render_async(view) =~ "Studio could not reach the configured Jido runtime."

    start_supervised!({Jido, name: @runtime})
    view |> element("#studio-refresh-turns") |> render_click()
    assert render_async(view) =~ "This instance is no longer resident in this partition."

    assert {:ok, view, _html} = live(conn, "/operations/inspect/agents/#{@id}/turns")
    assert render_async(view) =~ "The host must connect a Jido runtime"
  end

  test "explains a history timeout", %{conn: conn} do
    start_supervised!({Jido, name: @runtime})
    start_agent!(@runtime, Counter, @id, "review")
    # TurnHistory is shared, so only this module reads history while it is suspended.
    :ok = :sys.suspend(JidoStudio.TurnHistory)
    on_exit(fn -> :sys.resume(JidoStudio.TurnHistory) end)

    assert {:ok, view, _html} = live(conn, @path)
    render_async(view, 3_000)
    assert has_element?(view, ".studio-notice", "turn history took too long to respond")
  end

  test "applies the host authorization before opening a history link", %{conn: conn} do
    conn = init_test_session(conn, studio_test_access: "forbidden")
    assert {:error, {:redirect, %{to: "/login"}}} = live(conn, @path)
  end
end
