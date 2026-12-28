defmodule JidoStudio.Assets do
  @moduledoc false

  # Studio renders its CSS and JavaScript inline, so hosts need no asset build.
  @styles ~w(shell.css components.css definition.css definition_canvas.css)
  @shell_scripts ~w(shell.js definition_canvas.js)

  for file <- @styles ++ @shell_scripts do
    @external_resource Path.join(__DIR__, file)
  end

  @css Enum.map_join(@styles, &File.read!(Path.join(__DIR__, &1)))
  @shell_js Enum.map_join(@shell_scripts, &File.read!(Path.join(__DIR__, &1)))
  @canvas_js File.read!(Path.join(__DIR__, "definition_canvas.js"))

  @doc "Returns every Studio stylesheet, scoped to the `#studio-shell` element."
  @spec styles() :: String.t()
  def styles, do: @css

  @doc "Returns the scripts for the full Studio shell."
  @spec shell_script() :: String.t()
  def shell_script, do: @shell_js

  @doc "Returns the script for the definition canvas custom element."
  @spec canvas_script() :: String.t()
  def canvas_script, do: @canvas_js
end
