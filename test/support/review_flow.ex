defmodule JidoStudio.Test.ReviewFlow do
  @moduledoc false
  alias JidoStudio.Test.Counter.IncrementAction

  use Jido.Flow, name: "review_flow"

  flow do
    step("load", action: IncrementAction, params: %{amount: input(:amount)})

    parallel "checks" do
      action("first", IncrementAction, params: %{amount: result("load", :count)})
      action("second", IncrementAction, params: %{amount: 1})
    end

    choice "route" do
      option("large",
        condition: result("load", :count) > 5,
        action: IncrementAction,
        params: %{amount: result("load", :count)}
      )

      otherwise(action: IncrementAction, params: %{amount: 2})
    end

    output(%{count: result("route", :count), checks: result("checks")})
  end
end
