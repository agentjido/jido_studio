defmodule JidoStudio.Test.SlowAgent.RunAction do
  @moduledoc false
  alias Jido.Joi

  use Jido.Action,
    name: "run_slow_counter",
    schema: Joi.object(%{}),
    output_schema: Joi.object(%{count: Joi.integer()})

  # Outlasts the 100 ms turn timeout that the test router sets for this action.
  @impl true
  def run(_params, %{agent_state: %{count: count}}) do
    Process.sleep(300)
    {:ok, %{count: count + 1}}
  end
end
