defmodule JidoStudio.SignalActionsTest do
  use ExUnit.Case, async: true

  alias JidoStudio.SignalActions
  alias JidoStudio.Test.{Counter, SlowAgent}

  @increment %{agent: Counter, signal: Counter.Increment, type: "test.counter.increment"}

  defmodule UnbuildableSignal do
    @moduledoc false
    def new(_data), do: {:error, :invalid}
  end

  # Each test names its own runtime, so concurrent tests never share one.
  setup do
    runtime = Module.concat(__MODULE__, "Jido#{System.unique_integer([:positive])}")
    {:ok, runtime: runtime, scope: %{jido: runtime, partition: "review"}}
  end

  test "reports why a signal could not reach the instance", %{runtime: runtime, scope: scope} do
    assert SignalActions.dispatch(%{jido: nil, partition: nil}, "c", @increment) ==
             {:error, :not_configured}

    assert SignalActions.dispatch(scope, "c", @increment) == {:error, :runtime_unavailable}

    start_supervised!({Jido, name: runtime})
    assert SignalActions.dispatch(scope, "c", @increment) == {:error, :not_found}
  end

  test "reports a changed definition, a missing route and an unbuildable signal", %{
    runtime: runtime,
    scope: scope
  } do
    start_supervised!({Jido, name: runtime})
    {:ok, _pid} = Jido.start_agent(runtime, Counter, id: "c", partition: "review")

    assert SignalActions.dispatch(scope, "c", %{@increment | agent: SlowAgent}) ==
             {:error, :definition_changed}

    unrouted = %{agent: Counter, signal: SlowAgent.Run, type: "test.slow.run"}
    assert SignalActions.dispatch(scope, "c", unrouted) == {:error, :route_unavailable}

    assert SignalActions.dispatch(scope, "c", %{@increment | signal: UnbuildableSignal}) ==
             {:error, :invalid_signal}

    assert {:ok, %{status: :committed}} = SignalActions.dispatch(scope, "c", @increment)
  end

  test "uses the shared read timeout before it sends anything", %{
    runtime: runtime,
    scope: scope
  } do
    start_supervised!({Jido, name: runtime})
    {:ok, pid} = Jido.start_agent(runtime, Counter, id: "c", partition: "review")
    :ok = :sys.suspend(pid)
    on_exit(fn -> Process.alive?(pid) && :sys.resume(pid) end)

    assert SignalActions.dispatch(scope, "c", @increment) == {:error, :timeout}
  end
end
