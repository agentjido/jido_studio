# Plumbline requires Elixir 1.20. Older test lanes do not load it, so these
# contracts compile to nothing there and run only where Plumbline is available.
unless Code.ensure_loaded?(Plumbline.APICase) do
  defmodule Plumbline.APICase do
    @moduledoc false
    defmacro __using__(_opts), do: quote(do: import(Plumbline.APICase))
    defmacro public_api(_module, _block), do: nil
  end
end

defmodule JidoStudio.PublicAPITest do
  use Plumbline.APICase, async: true

  public_api JidoStudio do
  end

  public_api JidoStudio.Access do
    @spec allowed?(Phoenix.LiveView.Socket.t(), permission()) :: boolean()
    @spec put(Phoenix.LiveView.Socket.t(), level()) :: Phoenix.LiveView.Socket.t()
    @type level() :: :read_only | :all | {:forbidden, String.t()}
    @type permission() :: :read | :action
  end

  public_api JidoStudio.DefinitionComponents do
    @spec definition(map()) :: Phoenix.LiveView.Rendered.t()
    @spec frame(map()) :: Phoenix.LiveView.Rendered.t()
  end

  public_api JidoStudio.DefinitionGraph do
    @spec build(map(), map(), String.t(), String.t() | nil) :: map()
  end

  public_api JidoStudio.DefinitionSnapshot do
    @function from_visual_map: 1
    @spec from_visual_map(%{root: module(), agents: map(), flows: map()}, map()) :: map()
  end

  public_api JidoStudio.Router do
    @macro jido_studio: 1
    @macro jido_studio: 2
  end
end
