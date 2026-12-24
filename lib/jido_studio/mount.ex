defmodule JidoStudio.Mount do
  @moduledoc false

  import Phoenix.Component, only: [assign: 2, assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, redirect: 2]

  alias Plug.Conn.Query

  @scope_keys ~w(runtime node)

  @type runtime :: %{jido: atom() | nil, partition: String.t() | nil}

  @spec runtime(term(), term()) :: runtime()
  def runtime(jido, partition)
      when is_atom(jido) and jido not in [true, false] and
             (is_nil(partition) or (is_binary(partition) and byte_size(partition) > 0)) do
    %{jido: jido, partition: partition}
  end

  def runtime(_jido, _partition) do
    raise ArgumentError, "Studio expects a Jido runtime name and an optional nonempty partition"
  end

  @spec nonce_key(term()) :: atom() | %{optional(:style | :script) => atom()}
  def nonce_key(key) when is_atom(key) and key not in [true, false], do: key

  def nonce_key(%{} = keys) when map_size(keys) > 0 do
    if Enum.all?(keys, fn {kind, key} -> kind in [:style, :script] and is_atom(key) end),
      do: keys,
      else: invalid_nonce_key!()
  end

  def nonce_key(_key), do: invalid_nonce_key!()

  defp invalid_nonce_key!,
    do:
      raise(ArgumentError, "Studio expects :csp_nonce_assign_key to be an atom or a map of atoms")

  @spec session(Plug.Conn.t(), String.t(), atom() | map() | nil, boolean(), runtime()) :: map()
  def session(conn, mount_path, nonce_key, showcase?, runtime) do
    router = Phoenix.Controller.router_module(conn)

    %{
      "studio_path" => Phoenix.VerifiedRoutes.unverified_path(conn, router, mount_path),
      "studio_nonces" => %{
        style: nonce(conn, nonce_key, :style),
        script: nonce(conn, nonce_key, :script)
      },
      "studio_showcase" => showcase?,
      "studio_runtime" => runtime
    }
  end

  @spec on_mount(:default, map() | :not_mounted_at_router, map(), Phoenix.LiveView.Socket.t()) ::
          {:cont | :halt, Phoenix.LiveView.Socket.t()}
  def on_mount(:default, _params, session, socket) do
    case JidoStudio.Access.level(socket) do
      {:forbidden, path} ->
        {:halt, redirect(socket, to: path)}

      _allowed ->
        socket =
          socket
          |> assign(
            studio_path: session["studio_path"],
            studio_nonces: session["studio_nonces"],
            studio_showcase: session["studio_showcase"],
            studio_runtime: session["studio_runtime"]
          )
          |> attach_hook(:studio_scope, :handle_params, &assign_scope/3)

        {:cont, socket}
    end
  end

  @spec path(String.t(), String.t(), map()) :: String.t()
  def path(mount_path, relative_path, query) do
    path = String.trim_trailing(mount_path, "/") <> relative_path
    path = if path == "", do: "/", else: path
    if map_size(query) == 0, do: path, else: path <> "?" <> URI.encode_query(query)
  end

  @spec agent_path(String.t(), String.t(), map()) :: String.t()
  def agent_path(mount, id, scope), do: path(mount, agent_route(id), scope)
  @spec turns_path(String.t(), String.t(), map()) :: String.t()
  def turns_path(mount, id, scope), do: path(mount, agent_route(id) <> "/turns", scope)

  @spec decode_agent_id(String.t()) :: String.t()
  def decode_agent_id("~" <> id) when id in [".", ".."], do: id
  def decode_agent_id("~~" <> rest), do: "~" <> rest
  def decode_agent_id(segment), do: segment

  defp agent_route(id), do: "/agents/" <> URI.encode(agent_segment(id), &URI.char_unreserved?/1)

  # Browsers resolve dot segments even when they are percent-encoded.
  defp agent_segment(id) when id in [".", ".."], do: "~" <> id
  defp agent_segment("~" <> _rest = id), do: "~" <> id
  defp agent_segment(id), do: id

  defp assign_scope(_params, uri, socket) do
    query = URI.parse(uri).query || ""

    scope =
      query
      |> Query.decode()
      |> Map.take(@scope_keys)
      |> Map.filter(fn {_key, value} -> is_binary(value) and value != "" end)

    {:cont, assign(socket, :studio_scope, scope)}
  end

  defp nonce(conn, keys, kind) when is_map(keys), do: nonce(conn, Map.get(keys, kind), kind)
  defp nonce(_conn, nil, _kind), do: nil

  defp nonce(conn, key, _kind) when is_atom(key) do
    case conn.assigns[key] do
      value when is_binary(value) and value != "" -> value
      _ -> nil
    end
  end
end
