defmodule JidoStudio.Test.Counter.Increment do
  @moduledoc false
  alias Jido.Joi

  use Jido.Signal,
    type: "test.counter.increment",
    default_source: "/jido-studio-test",
    schema: Joi.object(%{amount: Joi.integer() |> Joi.min(1) |> Joi.max(10) |> Joi.default(1)})
end
