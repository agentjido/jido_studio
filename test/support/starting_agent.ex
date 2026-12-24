defmodule JidoStudio.Test.StartingAgent do
  @moduledoc false
  use Jido.Agent, name: "Starting counter", plugins: [JidoStudio.Test.AgentStartGate]
end
