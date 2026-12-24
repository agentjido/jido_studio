defmodule JidoStudio.ConnCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  using do
    quote do
      import Plug.Conn
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest
      import JidoStudio.ConnCase

      @endpoint JidoStudio.TestEndpoint
    end
  end

  setup _tags do
    {:ok, conn: Phoenix.ConnTest.init_test_session(Phoenix.ConnTest.build_conn(), %{})}
  end

  @doc "Starts an agent in the test runtime and returns its PID."
  def start_agent!(definition, id, partition) do
    {:ok, pid} = Jido.start_agent(JidoStudio.TestJido, definition, id: id, partition: partition)
    pid
  end

  @doc "Defines an agent whose state value must never appear in Studio."
  def review_definition do
    Jido.Agent.define!(%{
      name: "Review counter",
      description: "Counts items for review.",
      schema: Jido.Joi.object(%{value: Jido.Joi.string()}),
      initial_state: %{value: "fixture-state-value"}
    })
  end
end
