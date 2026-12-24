defmodule JidoStudio.Test.AgentStartGate do
  @moduledoc false
  use Jido.Plugin

  # Holds activation until the test registered as StartingAgent releases it.
  @impl true
  def child_spec(_init), do: Supervisor.child_spec({Agent, fn -> nil end}, id: __MODULE__)

  @impl true
  def await_ready(_pid, _opts) do
    send(JidoStudio.Test.StartingAgent, {:agent_starting, self()})

    receive do
      :finish_start -> :ok
    after
      10_000 -> {:error, :timeout}
    end
  end
end
