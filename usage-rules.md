# Jido Studio usage rules

Jido Studio is an embeddable Phoenix LiveView dashboard for a Jido v3 runtime.
The host application owns the endpoint, root layout, LiveView client,
authentication and the Jido runtime. Studio adds pages under one router path.

## Mount Studio in a host router

Import `JidoStudio.Router` and call `jido_studio/2` inside a browser scope that
already runs the host's session and authentication plugs.

```elixir
import JidoStudio.Router

scope "/" do
  pipe_through :browser
  jido_studio "/studio", jido: MyApp.Jido, partition: "operations"
end
```

- Pass `:jido` the registered name of a Jido runtime that the host starts under
  its own supervisor. Without it, Studio shows mount instructions instead of
  agents.
- Pass `:partition` a nonempty string, such as `"operations"`, to read one
  Jido partition. Omit it for the unpartitioned
  scope. Studio never lets a query parameter change the runtime or partition.
- Give each mount in one router a distinct `:live_session_name`.
- Set `showcase: true` only where reviewers should see the component page.
- Set `:csp_nonce_assign_key` to an atom, or to a map with `:style` and
  `:script` keys, when the host sends a nonce-based Content Security Policy.

## Control access from the host

Studio defaults to read-only access. Set the level in a host `on_mount` hook
passed through `:on_mount`, and return the updated socket.

```elixir
def on_mount(:default, _params, _session, socket) do
  level = if admin?(socket), do: :all, else: :read_only
  {:cont, JidoStudio.Access.put(socket, level)}
end
```

- Use `{:forbidden, "/local/path"}` to redirect a user before any Studio page
  renders. The path must start with `/`.
- Check `JidoStudio.Access.allowed?(socket, :action)` on the server before any
  handler changes runtime or stored data. Hiding a button is not enough.

## Render an agent definition

`JidoStudio.DefinitionSnapshot.from_visual_map/2` converts a trusted compiled
visual map into JSON-compatible data. `JidoStudio.DefinitionComponents.definition/1`
renders that data read-only, and `JidoStudio.DefinitionGraph.build/4` builds the
canvas graph for a selected route. These modules never start or call an agent.
Only pass definitions whose initial state the reader may see.

In a host LiveView, wrap `definition/1` in
`JidoStudio.DefinitionComponents.frame/1`. The frame renders Studio's styles
and the canvas script, so the definition looks as it does inside Studio.

```heex
<JidoStudio.DefinitionComponents.frame nonce={@csp_nonce}>
  <JidoStudio.DefinitionComponents.definition definition={@definition} ... />
</JidoStudio.DefinitionComponents.frame>
```

- Render one frame per page, and never on a page that Studio renders.
- Under a nonce-based Content Security Policy, pass the request's nonce with
  `:nonce`, or with `:style_nonce` and `:script_nonce`. A LiveView can't read
  connection assigns, so copy the nonce into the session with a `live_session`
  session callback, such as `session: {MyAppWeb.CSPNonce, :session, []}`, and
  assign it in `mount/3`.
- The canvas script runs when the page loads over HTTP. Link to the page with
  `href` rather than a LiveView `navigate`, or the canvas draws no connections
  and can't pan or zoom until the page reloads.
