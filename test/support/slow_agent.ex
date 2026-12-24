defmodule JidoStudio.Test.SlowAgent do
  @moduledoc false

  alias Jido.Joi
  alias JidoStudio.Test.SlowAgent.{Run, RunAction}

  use Jido.Agent, name: "Slow counter", description: "Takes longer than Studio waits."

  state do
    schema(Joi.object(%{count: Joi.integer()}))
    initial_state(%{count: 0})
  end

  routes do
    signal_source("/jido-studio-test/slow")
    route(Run.type(), RunAction)
  end
end
