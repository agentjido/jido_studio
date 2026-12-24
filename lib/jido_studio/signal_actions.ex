defmodule JidoStudio.SignalActions do
  @moduledoc false

  alias Jido.Agent.Route
  alias Jido.AgentServer
  alias Jido.Joi
  alias JidoStudio.{AgentReads, TurnTrace}

  @compile {:no_warn_undefined, [Jido, AgentServer, Route, Joi]}

  @spec buttons([map()], map()) :: [map()]
  def buttons(actions, %{module: agent_module} = agent) do
    for %{agent: ^agent_module, signal: signal} = action <- actions,
        type = signal.type(),
        {:ok, _route} <- [Route.select(agent, type)],
        schema = Joi.to_json_schema(signal.schema()),
        Map.get(schema, :required, []) == [],
        {:ok, payload} <- [signal.validate_data(%{})] do
      Map.merge(action, %{type: type, schema: schema, payload: payload})
    end
  end

  @turn_timeout 5_000

  @doc """
  Sends a host signal action to a resident agent and traces its turn.

  Lookup and snapshot failures use the same reasons as `JidoStudio.AgentReads`.
  The action can set `:timeout` in milliseconds for the turn call.
  """
  @spec dispatch(JidoStudio.Mount.runtime(), String.t(), map()) ::
          {:ok, map()} | {:error, atom() | {:turn_timeout, map()}}
  def dispatch(runtime, id, action) do
    with {:ok, pid} <- AgentReads.find_agent(runtime, id),
         {:ok, %{agent: agent}} <- AgentReads.read_snapshot(pid),
         :ok <- same_definition(agent, action),
         :ok <- routed(agent, action.type),
         {:ok, signal} <- build(action) do
      timeout = Map.get(action, :timeout, @turn_timeout)
      TurnTrace.run(pid, signal, Map.get(action, :reply_fields, []), timeout)
    end
  catch
    :exit, _reason -> {:error, :runtime_unavailable}
  end

  defp same_definition(%{module: module}, %{agent: module}), do: :ok
  defp same_definition(_agent, _action), do: {:error, :definition_changed}

  defp routed(agent, type) do
    case Route.select(agent, type) do
      {:ok, _route} -> :ok
      _error -> {:error, :route_unavailable}
    end
  end

  defp build(action) do
    case action.signal.new(%{}) do
      {:ok, signal} -> {:ok, signal}
      _error -> {:error, :invalid_signal}
    end
  end
end
