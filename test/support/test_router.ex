defmodule JidoStudio.TestRouter do
  @moduledoc false
  use Phoenix.Router

  import JidoStudio.Router
  import Phoenix.LiveView.Router, only: [fetch_live_flash: 2]

  alias JidoStudio.Test.Counter

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_query_params
    plug :fetch_session
    plug :fetch_live_flash
    plug :studio_nonce
  end

  scope "/operations" do
    pipe_through :browser

    jido_studio("/inspect",
      showcase: true,
      csp_nonce_assign_key: %{style: :studio_style_nonce, script: :studio_script_nonce},
      on_mount: [__MODULE__]
    )

    jido_studio("/runtime",
      live_session_name: :runtime_studio,
      csp_nonce_assign_key: :studio_style_nonce,
      jido: JidoStudio.TestJido,
      partition: "review",
      on_mount: [__MODULE__]
    )

    # Each async LiveView test module starts its own runtime behind its own mount.
    jido_studio("/agents-runtime",
      live_session_name: :agents_studio,
      jido: JidoStudio.TestJido.Agents,
      partition: "review",
      on_mount: [__MODULE__]
    )

    jido_studio("/overview-runtime",
      live_session_name: :overview_studio,
      jido: JidoStudio.TestJido.Overview,
      partition: "review",
      on_mount: [__MODULE__]
    )

    jido_studio("/turns-runtime",
      live_session_name: :turns_studio,
      jido: JidoStudio.TestJido.Turns,
      partition: "review",
      on_mount: [__MODULE__]
    )
  end

  scope "/" do
    pipe_through :browser
    jido_studio("/", live_session_name: :root_studio, jido: JidoStudio.TestJido)
  end

  def on_mount(:default, _params, session, socket) do
    access =
      case session["studio_test_access"] do
        "allowed" -> :all
        "forbidden" -> {:forbidden, "/login"}
        "disconnect_only" -> disconnect_only(socket)
        _ -> :read_only
      end

    socket =
      socket
      |> JidoStudio.Access.put(access)
      |> Phoenix.Component.assign(
        studio_agents_action:
          session["studio_test_host_links"] && %{label: "Start", path: "/start"},
        studio_agents_definition:
          session["studio_test_host_links"] && %{label: "Definition", path: "/definition"},
        studio_definition_path: session["studio_test_host_links"] && "/definition",
        studio_signal_actions: [
          %{
            agent: Counter,
            signal: Counter.Increment,
            label: "Increment counter",
            reply_fields: [:count]
          },
          %{
            agent: JidoStudio.Test.SlowAgent,
            signal: JidoStudio.Test.SlowAgent.Run,
            label: "Run slowly",
            timeout: 10
          }
        ]
      )

    {:cont, socket}
  end

  defp disconnect_only(socket) do
    if Phoenix.LiveView.connected?(socket), do: {:forbidden, "/login"}, else: :read_only
  end

  defp studio_nonce(conn, _opts) do
    conn
    |> assign(:studio_style_nonce, "style-nonce")
    |> assign(:studio_script_nonce, "script-nonce")
  end
end
