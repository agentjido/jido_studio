defmodule JidoStudio.TurnHistoryTest do
  use ExUnit.Case, async: false

  alias JidoStudio.TurnHistory

  @start [:jido, :agent_server, :turn, :start]
  @settled [:jido, :agent_server, :turn, :settled]
  @attempt [:jido, :ai, :model, :context_explanation]
  @scope %{agent_id: "same", turn_id: "same-turn", trace_id: "same-trace", span_id: "same-span"}
  @summary %{messages: 0, bytes_by_role: %{}}

  test "retains only eight distinct attempts and rejects untrusted fields before storage" do
    event(@start)
    for n <- 1..10, _copy <- 1..2, do: attempt(n)
    attempt(11, %{version: 2})
    attempt(12, %{entries: :malformed})
    attempt(13, %{stage: :forged})
    attempt(14, %{projected: %{messages: 1, bytes_by_role: %URI{}}})
    attempt(15, %{client_invoked: false})
    attempt(16, %{entries: List.duplicate(%{}, 49)})
    event(@settled)

    assert [%{context: %{attempts: attempts, truncated: true, rejected: true}}] = list()
    assert Enum.map(attempts, & &1.model_call) == Enum.to_list(3..10)
    refute :erlang.term_to_binary(attempts) =~ "hidden"
    assert [%{id: "same-turn"} = row] = TurnHistory.list(self(), 1_000)
    refute Map.has_key?(row, :context)
  end

  test "a report must match an active Turn and cannot arrive after settlement" do
    attempt(1)
    event(@start)
    for field <- Map.keys(@scope), do: attempt(1, %{}, Map.put(@scope, field, "different"))
    event(@settled)
    attempt(1)
    assert [%{context: :missing}] = list()
  end

  test "identical correlation across two workers fails closed" do
    event(@start)
    attempt(1)
    Task.async(fn -> event(@start) end) |> Task.await()
    attempt(2)
    event(@settled)
    assert [%{context: :rejected}] = list()
  end

  test "a rejected report is distinguishable from no event" do
    event(@start)
    attempt(1, %{version: 2})
    event(@settled)
    assert [%{context: :rejected}] = list()
  end

  defp event(name), do: :telemetry.execute(name, %{}, @scope)

  defp attempt(n, updates \\ %{}, scope \\ @scope) do
    report = %{
      version: 1,
      model_attempt_id: "attempt-#{n}",
      model_attempt: n,
      model_call: n,
      request_id: "hidden-request",
      run_id: "hidden-run",
      stage: :invoked,
      client_invoked: true,
      thread_rev: 2,
      budget: nil,
      details: :complete,
      entry_count: 0,
      entries: [],
      projected: Map.put(@summary, :hidden, "hidden-data"),
      prepared: @summary,
      operations: [%{name: "hidden-operation", changed: true}],
      truncated: false,
      raw: "hidden-prompt"
    }

    :telemetry.execute(@attempt, %{}, Map.put(scope, :explanation, Map.merge(report, updates)))
  end

  defp list, do: TurnHistory.list(self(), 1_000, @scope.turn_id)
end
