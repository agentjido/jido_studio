# Fail on a new or missing example until it has a host context below.
examples =
  for file <- ["README.md" | Path.wildcard("docs/guides/*.md")],
      [_, code] <- Regex.scan(~r/^```elixir\n(.*?)^```/ms, File.read!(file)),
      do: code

[
  deps,
  runtime,
  counter,
  router,
  calls,
  socket,
  failed,
  policy,
  restricted,
  partition,
  start_scoped,
  nonce,
  csp,
  graph,
  view
] = examples

Code.compile_string(
  """
  defmodule MyApp.MixProject do
    #{deps}
  end
  #{runtime}
  #{counter}
  #{policy}
  #{nonce}

  defmodule MyAppWeb.Endpoint do
    use Phoenix.Endpoint, otp_app: :jido_studio
    @session_options [store: :cookie, key: "_example", signing_salt: "example"]
    #{socket}
  end

  defmodule MyAppWeb.PageController do
    use Phoenix.Controller, formats: [:html]
    def home(conn, _params), do: text(conn, "Home")
  end

  defmodule MyAppWeb.Router do
    use Phoenix.Router
    import Phoenix.LiveView.Router
    pipeline :browser do
      plug :fetch_session
    end
    #{router}
    #{partition}
    live "/counter-definition", MyAppWeb.CounterDefinitionLive
  end

  defmodule MyAppWeb do
    defmacro __using__(:live_view) do
      quote do
        use Phoenix.LiveView
        use Phoenix.VerifiedRoutes, endpoint: MyAppWeb.Endpoint, router: MyAppWeb.Router
      end
    end
  end
  #{view}
  """,
  "README.md"
)

for {name, mount} <- [{"Restricted", restricted}, {"CSP", csp}] do
  Code.compile_string(
    """
    defmodule MyAppWeb.#{name}Router do
      use Phoenix.Router
      import JidoStudio.Router
      #{mount}
    end
    """,
    "README.md"
  )
end

[{:jido, requirement}, {:jido_studio, opts}] = MyApp.MixProject.deps()
true = Version.match?(to_string(Application.spec(:jido, :vsn)), requirement)
true = opts[:github] == "agentjido/jido_studio" and String.length(opts[:ref]) == 40
Application.put_env(:jido_studio, MyAppWeb.Endpoint, server: false)
{:ok, _} = MyAppWeb.Endpoint.start_link()
{:ok, _} = MyApp.Jido.start_link([])
{_, bindings} = Code.eval_string(calls, [], file: "README.md")
{{:failed, 2, _}, _} = Code.eval_string(failed, bindings, file: "README.md")
{{:ok, _}, _} = Code.eval_string(start_scoped, [], file: "README.md")

{[{"signal", "handler", _}, {"handler", "state", _}], _} =
  Code.eval_string(graph, [], file: "README.md")

socket = %Phoenix.LiveView.Socket{endpoint: MyAppWeb.Endpoint}
{:cont, denied} = MyAppWeb.StudioPolicy.on_mount(:default, %{}, %{}, socket)
false = JidoStudio.Access.allowed?(denied, :read)
conn = MyAppWeb.CSPNonce.call(Plug.Test.conn(:get, "/studio"), [])
[header] = Plug.Conn.get_resp_header(conn, "content-security-policy")
true = String.contains?(header, "'nonce-#{conn.assigns.csp_nonce}'")
{:ok, mounted} = MyAppWeb.CounterDefinitionLive.mount(%{}, %{}, socket)
html = mounted.assigns |> MyAppWeb.CounterDefinitionLive.render() |> Phoenix.HTML.Safe.to_iodata()
true = String.contains?(IO.iodata_to_binary(html), "counter.increment")
