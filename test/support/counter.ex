defmodule JidoStudio.Test.Counter do
  @moduledoc false

  alias Jido.Joi
  alias JidoStudio.Test.Counter.{Increment, IncrementAction}

  use Jido.Agent, name: "Test counter", description: "Counts increments sent from Studio."

  state do
    schema(Joi.object(%{count: Joi.integer()}))
    initial_state(%{count: 0})
  end

  routes do
    signal_source("/jido-studio-test/counter")

    route Increment.type(), IncrementAction do
      reply("test.counter.updated", from: output())
    end
  end
end
