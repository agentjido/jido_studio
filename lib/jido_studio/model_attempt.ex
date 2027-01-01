defmodule JidoStudio.ModelAttempt do
  @moduledoc false

  # Treat the optional telemetry event as untrusted input. Do not retain the
  # original map, even when the host provides fields added in a later version.
  @roles [:system, :user, :assistant, :tool, :developer, :other]
  @changes [:unchanged, :changed, :shortened, :removed, :unavailable, :excluded]
  @reasons [
    :projected,
    :request_not_completed,
    :not_eligible,
    :incomplete_tool_exchange,
    :outside_context_window
  ]
  @limits [
    :model_calls,
    :elapsed_ms,
    :input_tokens,
    :output_tokens,
    :total_tokens,
    :total_cost,
    :cost_unavailable,
    :usage_unavailable,
    :closed,
    :unknown
  ]
  @stages [:projected, :prepared, :replayed, :invoked]

  @doc "Returns a bounded display record and a server-only key for duplicate detection."
  @spec read(term()) :: {binary(), map()} | nil
  def read(%{version: 1, model_attempt_id: id, entries: entries, operations: operations} = report)
      when not is_struct(report) and is_binary(id) and byte_size(id) in 1..128 and
             length(entries) <= 48 and length(operations) <= 2 do
    with {initial, final} <- summaries(report),
         call when not is_nil(call) <- positive(report[:model_call]),
         attempt when not is_nil(attempt) <- positive(report[:model_attempt]),
         size when is_integer(size) and size >= length(entries) <- count(report[:entry_count]),
         rows when is_list(rows) <- decisions(entries) do
      {:binary.copy(id),
       %{
         model_call: call,
         model_attempt: attempt,
         thread_rev: count(report[:thread_rev]),
         stage: report.stage,
         budget: allowed(report[:budget], @limits),
         details: details(report[:details], rows),
         projected: initial,
         prepared: final,
         entries: rows,
         entry_count: size,
         truncated: report[:truncated] == true or length(rows) < size,
         operations: operations(operations)
       }}
    else
      _ -> nil
    end
  end

  def read(_), do: nil

  defp summaries(%{stage: stage, client_invoked: invoked, projected: from, prepared: to})
       when stage in @stages and invoked == (stage == :invoked) do
    case {summary(from), summary(to)} do
      {%{} = initial, nil} when stage == :projected and is_nil(to) -> {initial, nil}
      {%{} = initial, %{} = final} when stage != :projected -> {initial, final}
      _ -> nil
    end
  end

  defp summaries(_), do: nil

  defp decisions(entries) do
    rows = Enum.map(entries, &entry/1)
    if Enum.all?(rows) and length(Enum.uniq_by(rows, & &1.seq)) == length(rows), do: rows
  end

  defp details(:complete, rows) do
    if Enum.any?(rows, &(&1.change == :unavailable)), do: :partial, else: :complete
  end

  defp details(:partial, _), do: :partial
  defp details(_, _), do: :unavailable

  defp operations(operations) do
    for %{name: name, changed: changed} <- operations,
        name in ["model-request", "react-context"],
        is_boolean(changed),
        do: %{name: :binary.copy(name), changed: changed}
  end

  defp positive(n) when is_integer(n) and n > 0, do: count(n)
  defp positive(_), do: nil

  defp summary(%{messages: n, bytes_by_role: bytes})
       when is_map(bytes) and not is_struct(bytes) do
    if messages = count(n) do
      sizes = for role <- @roles, size = count(bytes[role]), into: %{}, do: {role, size}
      %{messages: messages, bytes_by_role: sizes}
    end
  end

  defp summary(_), do: nil

  defp entry(%{seq: seq, state: state, reason: reason, change: change} = entry)
       when not is_struct(entry) and state in [:included, :excluded, :unknown] and
              change in @changes and
              (state != :unknown or change == :unavailable) and
              state == :excluded == (change == :excluded) do
    if number = count(seq) do
      %{
        seq: number,
        state: state,
        reason: allowed(reason, @reasons) || :unknown,
        role: allowed(entry[:role], @roles),
        change: change,
        before_bytes: count(entry[:before_bytes]),
        after_bytes: count(entry[:after_bytes])
      }
    end
  end

  defp entry(_), do: nil
  defp allowed(value, options), do: if(value in options, do: value)
  defp count(n) when is_integer(n) and n in 0..0x7FFFFFFFFFFFFFFF, do: n
  defp count(_), do: nil
end
