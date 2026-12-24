defmodule JidoStudio.Test.SlowAgent.Run do
  @moduledoc false
  alias Jido.Joi

  use Jido.Signal,
    type: "test.slow.run",
    default_source: "/jido-studio-test",
    schema: Joi.object(%{})
end
