defmodule JidoStudio.Test.ReviewAgent do
  @moduledoc false
  alias Jido.Joi
  alias JidoStudio.Test.Counter.Increment

  use Jido.Agent, name: "Review agent", description: "Routes a review through a flow."

  state do
    schema(Joi.object(%{count: Joi.integer()}))
    initial_state(%{count: 0})
  end

  topology do
    agent(:counters, JidoStudio.Test.Counter, count: 2)

    connections do
      connect("test.counter.increment", from: :root, to: :counters, delivery: :broadcast)
    end
  end

  routes do
    signal_source("/jido-studio-test/review")

    route Increment.type(), JidoStudio.Test.ReviewFlow do
      reply("test.review.done", from: output())
    end
  end
end
