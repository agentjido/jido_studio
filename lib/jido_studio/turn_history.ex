defmodule JidoStudio.TurnHistory do
  @moduledoc false
  use GenServer

  alias JidoStudio.ModelAttempt

  @started [:jido, :agent_server, :turn, :start]
  @settled [:jido, :agent_server, :turn, :settled]
  @attempt [:jido, :ai, :model, :context_explanation]
  @capacity 512
  @page_limit 50
  @report_window 64
  @attempt_limit 8
  @fields [:signal_id, :signal_type, :status, :stage, :committed?, :trace_id, :span_id]

  @spec start_link(term()) :: GenServer.on_start()
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Reads recent summaries for one worker, with reports only for the selected Turn."
  @spec list(pid(), timeout(), String.t() | nil) :: [map()]
  def list(worker, timeout, selected \\ nil),
    do: GenServer.call(__MODULE__, {:list, worker, selected}, timeout)

  @impl true
  def init(nil) do
    Process.flag(:trap_exit, true)
    :telemetry.detach(__MODULE__)

    :ok =
      :telemetry.attach_many(
        __MODULE__,
        [@started, @attempt, @settled],
        &__MODULE__.record/4,
        self()
      )

    {:ok, %{next: 0, turns: :queue.new(), pending: %{}, reports: %{}}}
  end

  @impl true
  def terminate(_reason, _state), do: :telemetry.detach(__MODULE__)

  @doc false
  @spec record([atom()], map(), map(), pid()) :: :ok
  def record(@started, _, metadata, receiver) do
    if key = correlation(metadata), do: GenServer.cast(receiver, {:started, self(), key})
    :ok
  end

  def record(@attempt, _, %{explanation: explanation} = metadata, receiver) do
    # Model Actions can run in a different process. Bind them to the exact
    # worker that emitted both boundaries of the same AgentServer span.
    if key = correlation(metadata) do
      GenServer.cast(receiver, {:attempt, key, ModelAttempt.read(explanation)})
    end

    :ok
  end

  def record(@settled, _, %{turn_id: id} = metadata, receiver) when is_binary(id) do
    turn =
      metadata
      |> Map.take(@fields)
      |> Map.merge(%{id: id, settled_at: DateTime.utc_now()})

    GenServer.cast(receiver, {:settled, self(), correlation(metadata), turn})
  end

  def record(_event, _measurements, _metadata, _receiver), do: :ok

  defp correlation(%{turn_id: turn, agent_id: agent, trace_id: trace, span_id: span}) do
    if Enum.all?([turn, agent, trace, span], &(is_binary(&1) and byte_size(&1) in 1..128)),
      do: {turn, agent, trace, span}
  end

  defp correlation(_), do: nil

  @impl true
  def handle_cast({:started, worker, key}, state) do
    pending = state.pending

    item = %{
      worker: worker,
      attempts: [],
      rejected: false,
      truncated: false,
      order: System.unique_integer([:monotonic])
    }

    pending =
      cond do
        Map.has_key?(pending, key) ->
          Map.put(pending, key, %{item | worker: :ambiguous})

        map_size(pending) < @capacity ->
          Map.put(pending, key, item)

        true ->
          {oldest, _} = Enum.min_by(pending, fn {_, row} -> row.order end)
          pending |> Map.delete(oldest) |> Map.put(key, item)
      end

    {:noreply, %{state | pending: pending}}
  end

  def handle_cast({:attempt, key, report}, state) do
    case state.pending[key] do
      %{worker: worker} = row when is_pid(worker) ->
        {:noreply, put_in(state, [:pending, key], add_report(row, report))}

      _ ->
        {:noreply, state}
    end
  end

  def handle_cast({:settled, worker, key, turn}, state) do
    {item, pending} = Map.pop(state.pending, key)
    index = state.next
    reports = Map.delete(state.reports, index - @report_window)
    {slot, reports} = store(reports, index, item, worker)
    turns = if index >= @capacity, do: :queue.drop_r(state.turns), else: state.turns
    turns = :queue.in_r({worker, turn, slot}, turns)
    {:noreply, %{state | next: index + 1, turns: turns, pending: pending, reports: reports}}
  end

  defp add_report(row, nil), do: %{row | rejected: true}

  defp add_report(row, {id, report}) do
    if List.keymember?(row.attempts, id, 0) do
      row
    else
      items = [{id, report} | row.attempts]

      %{
        row
        | attempts: Enum.take(items, @attempt_limit),
          truncated: row.truncated or length(items) > @attempt_limit
      }
    end
  end

  defp store(reports, index, %{worker: worker, attempts: [_ | _] = attempts} = row, worker) do
    context = %{
      attempts: attempts |> Enum.reverse() |> Enum.map(&elem(&1, 1)),
      truncated: row.truncated,
      rejected: row.rejected
    }

    {index, Map.put(reports, index, context)}
  end

  defp store(reports, _, nil, _), do: {nil, reports}
  defp store(reports, _, %{worker: worker, rejected: false}, worker), do: {nil, reports}
  defp store(reports, _, _, _), do: {:rejected, reports}

  @impl true
  def handle_call({:list, worker, selected}, _from, state) do
    matches =
      for {^worker, turn, slot} <- :queue.to_list(state.turns) do
        if turn.id == selected do
          Map.put(turn, :context, context(state.reports, slot))
        else
          turn
        end
      end

    {:reply, Enum.take(matches, @page_limit), state}
  end

  defp context(_reports, nil), do: :missing
  defp context(_reports, :rejected), do: :rejected
  defp context(reports, slot), do: Map.get(reports, slot, :expired)
end
