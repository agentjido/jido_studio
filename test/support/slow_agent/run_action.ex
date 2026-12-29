defmodule JidoStudio.Test.SlowAgent.RunAction do
  @moduledoc false
  alias Jido.Joi

  use Jido.Action,
    name: "run_slow_counter",
    schema: Joi.object(%{}),
    output_schema: Joi.object(%{count: Joi.integer()})

  # Holds the turn past the 10 ms timeout that the test router sets for this
  # action, until the test registered as SlowAgent releases it.
  @impl true
  def run(_params, %{agent_state: %{count: count}}) do
    send(JidoStudio.Test.SlowAgent, {:slow_run, self()})

    receive do
      :finish_run -> {:ok, %{count: count + 1}}
    after
      10_000 -> {:error, :timeout}
    end
  end
end
