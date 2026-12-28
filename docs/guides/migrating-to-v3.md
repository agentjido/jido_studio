# Migrating Studio from Jido v2 to v3

Status: current for the v3 rebuild. Reviewed 2026-12-28 against the
[v2 router](https://github.com/agentjido/jido_studio/blob/3fd2d467de35ab2f0cd9e6d097d076d0522085f2/lib/jido_studio/router.ex),
[v3 router](https://github.com/agentjido/jido_studio/blob/main/lib/jido_studio/router.ex)
and [public API contract](https://github.com/agentjido/jido_studio/blob/main/test/plumbline/api_test.exs).

**Keep the `v2.x` branch if you need Jido 2, remote nodes or persisted Studio history.**
The v3 dashboard reads a local Jido 3 runtime. It does not import v2 data.
Try it in a separate host before switching traffic. See the
[README](https://github.com/agentjido/jido_studio#readme) for the Git dependency
and the supported Jido prerelease.

## Move the mount and access policy together

Keep `import JidoStudio.Router` and `jido_studio "/studio"` inside an authenticated
browser scope. Remove unknown options before compiling: v3 validates them.

| v2 mount or host integration | What to use in v3 |
| --- | --- |
| `:jido_instance` or its application setting | Start Jido in the host and pass its registered name as `:jido`. Without it, Studio mounts disconnected. Use `:partition` for one named partition and a distinct `:live_session_name` for each additional mount. URL parameters cannot select another runtime. |
| `:resolver`, `JidoStudio.Resolver.resolve_user/1` and `resolve_access/1` | Authenticate in the host and call `JidoStudio.Access.put/2` from a host `:on_mount` hook on both initial and connected mounts. Use `{:forbidden, "/login"}` to deny access, `:read_only` for viewers and `:all` for operators. Missing policy defaults to **read-only**, which still permits viewing. |
| `JidoStudio.Hooks`, automatic `current_user` session data | Keep `:on_mount` and supply your own session data. Host hooks run before Studio checks access. Do not depend on Studio to resolve a user. |
| Studio root layout, `:host_app_js_path`, `:socket_path` | Use the host root layout and LiveSocket client. Match the endpoint socket path to that client. Remove the old Studio asset imports. |
| `:csp_nonce_assign_key` with `:img` | Keep a single assign key or a map of `:style` and `:script` keys. Remove `:img`. The host must set the corresponding nonce header and connection assigns. |
| `:extension_modules`, `JidoStudio.Extension`, `JidoStudio.AgentPresenter` and presenter registry | Mount custom pages, links and controls in your own router. No extension or presenter callbacks run. Use `JidoStudio.DefinitionSnapshot`, `JidoStudio.DefinitionGraph` and `JidoStudio.DefinitionComponents` for definition views. |
| `JidoStudio.version()` | Read `Application.spec(:jido_studio, :vsn)` after the application loads. It returns a charlist. |

## Replace bookmarks and operator workflows

Paths below are relative to the mount. Rebuild links from the v3 list rather
than forwarding old slug URLs: a slug could now match an unrelated instance ID.

| v2 page | v3 replacement or limit |
| --- | --- |
| `/` | Overview checks connectivity and counts resident agents. It no longer shows fleet incidents. |
| `/agents`, `/agents/:slug`, `/agents/:slug/:instance_id` and its `/:section` tabs | `/agents` lists residents. Select an instance for `/agents/:agent_id` and `/agents/:agent_id/turns`. Start agents in the host. The snapshot summarizes state without displaying values. Host-provided signal actions replace the generic runner. There is no built-in chat, editing, follow or presence view. |
| `/catalog`, `/registry` | No catalog page. Use your host's discovery UI or embed a definition for a known agent. |
| `/activity`, `/actions` and their details, `/signals`, `/traces` and their details | Per-instance turns cover recent outcomes only. Keep external observability for global search, spans, evals and delegation history. |
| `/threads` and thread details, `/workflows` and workflow details, `/diagnostics` | No matching page. Keep the v2 tools or use the service that owns those records. |
| `/settings`, `/guide`, `/about`, extension and messaging pages | Configure the host directly. Studio has no replacement pages. `:showcase` exposes only a component preview at `/components`. |

## Retire v2 services without losing records

Remove `JidoStudio.Runtime` from the host supervision tree. The Studio application
starts its own history collector. Remove the v2 `:jido_studio` application settings
for PubSub, runtime startup, cluster, Live Ops, branding, interactions, threads,
tracing, delegation, evals, persistence and extensions. There is no compatibility
layer for other v2 modules, callbacks or Mix tasks outside the v3 public contract.
See the [v2 feature inventory](https://github.com/agentjido/jido_studio/blob/main/docs/roadmaps/jido-studio-v2-inventory.md)
for the original interfaces and storage backends.

Keep old files and database tables accessible to the v2 host until you have
verified retention and rollback. Studio emits no telemetry events of its own.
It listens for Jido's `[:jido, :agent_server, :turn, :settled]` events and
keeps up to 512 summaries in memory per node. The page shows at most 50 for
the current worker. Restarting the worker changes which turns are visible.

Before switching over, verify an unauthenticated request is blocked, a viewer
cannot dispatch, and an operator can see an expected instance and its next
turn in the intended partition. Check the same URL after reconnecting.
