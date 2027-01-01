defmodule JidoStudio.ModelContextTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias JidoStudio.{ModelAttempt, ModelContext}

  @before %{messages: 2, bytes_by_role: %{system: 31, tool: 871, private: 555}}
  @after_summary %{messages: 1, bytes_by_role: %{tool: 96}}
  @included %{
    seq: 2,
    role: :tool,
    state: :included,
    reason: :projected,
    change: :shortened,
    before_bytes: 871,
    after_bytes: 96,
    content: "private-result"
  }
  @operation %{name: "react-context", changed: true, args: "private-data"}

  test "comparison displays only sanitized changes for two attempts" do
    excluded = %{seq: 1, state: :excluded, reason: :incomplete_tool_exchange, change: :excluded}
    first = report(%{entry_count: 3, entries: [excluded, @included], details: :partial})

    second =
      report(%{model_attempt: 2, stage: :prepared, client_invoked: false, budget: :model_calls})

    html = show([first, second], "1", "2")

    assert html =~ "Call 1 · Attempt 1"
    assert html =~ "Call 1 · Attempt 2"
    assert html =~ "Client invoked"
    assert html =~ "Client was not invoked. Model call limit reached."
    assert html =~ "Incomplete tool exchange"
    assert html =~ "Showing 2 of 3 entries."
    assert html =~ "Some entry changes are unknown."
    assert html =~ "871 → 96"
    assert html =~ "Shortened"
    assert html =~ "react-context"
    assert html =~ "96 B"
    assert html =~ "2 messages"
    assert html =~ "1 message"
    refute html =~ "private"
    refute html =~ "555"
    refute html =~ "internal-id"
  end

  test "a missing preparation and a replay have distinct labels" do
    stopped =
      report(%{
        stage: :projected,
        client_invoked: false,
        prepared: nil,
        budget: :elapsed_ms,
        projected: %{messages: 0, bytes_by_role: %{}},
        entries: [],
        operations: [],
        entry_count: 0
      })

    replay =
      report(%{stage: :replayed, client_invoked: false, details: :unavailable, model_attempt: 2})

    html = show([stopped, replay], "1", "2")
    assert html =~ "Projected only"
    assert html =~ "Time limit reached."
    assert html =~ "Request not prepared"
    assert html =~ "The projected context was empty."
    assert html =~ "Replayed"
    assert html =~ "Entry details are unavailable."
    refute html =~ "Client invoked"
  end

  test "missing and expired history remain distinct and out-of-range choices stay local" do
    assert inspector(:expired, nil, nil) =~ "These reports expired."
    assert inspector(:missing, nil, nil) =~ "No report was recorded."
    html = show([report(%{}), report(%{model_attempt: 2})], "other-turn", "99")
    assert html =~ "studio-context-attempt-1"
    refute html =~ "studio-context-attempt-2"
    assert html =~ "studio-context-compare-2"
    refute html =~ "other-turn"
  end

  test "unknown decisions preserve the other rows without guessing a change" do
    unknown = %{seq: 3, state: :unknown, reason: :unknown, change: :unavailable}
    attempt = report(%{entries: [@included, unknown], entry_count: 2})
    assert attempt.details == :partial
    html = show([attempt], "1", nil)
    assert html =~ "Unknown"
    assert html =~ "Shortened"
    assert html =~ "Unavailable"
    assert inspector(:rejected, nil, nil) =~ "could not verify"
    assert is_nil(ModelAttempt.read(raw(%{entries: [%{unknown | change: :shortened}]})))
  end

  test "malformed records cannot create duplicate rows or contradictory selections" do
    for invalid <- [
          %{entries: [@included, @included], entry_count: 2},
          %{entries: [%{@included | state: :excluded}]},
          %{entries: [%{@included | change: :excluded}]},
          %{entries: [%{@included | seq: -1}]},
          %{entries: [nil]},
          %{entry_count: 0},
          %{model_call: 0},
          %{model_attempt: -1},
          %{prepared: nil},
          %{projected: %{messages: :unknown, bytes_by_role: %{}}},
          %{operations: List.duplicate(@operation, 3)}
        ] do
      assert is_nil(ModelAttempt.read(raw(invalid))), inspect(invalid)
    end
  end

  defp report(attrs) do
    assert {"internal-id", report} = ModelAttempt.read(raw(attrs))
    report
  end

  defp raw(attrs) do
    Map.merge(
      %{
        version: 1,
        model_attempt_id: "internal-id",
        model_call: 1,
        model_attempt: 1,
        stage: :invoked,
        client_invoked: true,
        details: :complete,
        projected: @before,
        prepared: @after_summary,
        operations: [@operation],
        entries: [@included],
        entry_count: 1
      },
      attrs
    )
  end

  defp show(attempts, chosen, compare),
    do: inspector(%{attempts: attempts, truncated: false}, chosen, compare)

  defp inspector(context, attempt, compare) do
    render_component(&ModelContext.inspector/1,
      context: context,
      path: "/turns?turn=local",
      attempt: attempt,
      compare: compare
    )
  end
end
