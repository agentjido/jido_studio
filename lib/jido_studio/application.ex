defmodule JidoStudio.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [JidoStudio.TurnHistory, {Task.Supervisor, name: JidoStudio.TurnTrace.Supervisor}]
    Supervisor.start_link(children, strategy: :one_for_one)
  end
end
