defmodule JidoStudio.MountTest do
  use JidoStudio.ConnCase, async: true

  test "mounts Studio with the shell, navigation and showcase link", %{conn: conn} do
    assert {:ok, view, _html} = live(conn, "/operations/inspect")

    assert has_element?(
             view,
             ~s(#studio-navigation a[aria-current=page][href="/operations/inspect"])
           )

    assert has_element?(view, "#studio-sidebar-toggle[aria-expanded=true]")
    assert has_element?(view, "#studio-theme-toggle[aria-pressed=false]")
    assert has_element?(view, "#studio-main #studio-overview")
    assert has_element?(view, ~s(#studio-navigation a[href="/operations/inspect/components"]))
    assert has_element?(view, "#studio-jido-version code")
  end

  test "keeps a root mount path and shows the runtime scope on agent pages", %{conn: conn} do
    assert {:ok, view, _html} = live(conn, "/agents?runtime=dev")
    assert has_element?(view, ~s(#studio-navigation a[href="/?runtime=dev"]), "Overview")
    assert has_element?(view, "#studio-scope", "Runtime · JidoStudio.TestJido")
    refute has_element?(view, "#studio-scope", "Partition")

    assert {:ok, view, _html} = live(conn, "/operations/runtime/agents")
    assert has_element?(view, "#studio-scope", "Partition · review")

    assert {:ok, view, _html} = live(conn, "/agents/missing")
    assert render_async(view) =~ "Studio could not reach the configured Jido runtime."
    refute has_element?(view, "#studio-definition-link")
  end

  test "preserves scoped mount paths, safe query keys, and the active example across patches",
       %{conn: conn} do
    path =
      "/operations/inspect/components?node=worker%40local&runtime=dev&tab=empty&private=hidden"

    assert {:ok, view, _html} = live(conn, path)

    assert has_element?(
             view,
             ~s(#studio-navigation a[aria-current=page][href="/operations/inspect/components?node=worker%40local&runtime=dev"])
           )

    assert has_element?(view, "#studio-scope", "Node · worker@local")
    assert has_element?(view, ".studio-empty")
    refute has_element?(view, ".studio-table")
    view |> element(".studio-tabs a", "Instances") |> render_click()
    assert_patch(view, "/operations/inspect/components?node=worker%40local&runtime=dev")
    assert has_element?(view, ".studio-table tbody tr")
  end

  test "applies host CSP nonces and supports a second mount with the showcase disabled",
       %{conn: conn} do
    html = conn |> get("/operations/inspect") |> html_response(200)
    assert html =~ ~s(id="studio-shell-styles" nonce="style-nonce")
    assert html =~ ~s(id="studio-shell-script" nonce="script-nonce")

    assert {:ok, view, html} = live(conn, "/operations/runtime")
    assert html =~ ~s(id="studio-shell-script" nonce="style-nonce")
    refute has_element?(view, "#studio-navigation a[aria-label=Components]")
  end

  test "combines search and status filters and retains them across review states", %{conn: conn} do
    assert {:ok, view, _html} = live(conn, "/operations/inspect/components?runtime=dev")

    view
    |> form("#studio-instance-filters", filters: %{q: "  SIGNAL ", status: "online"})
    |> render_submit()

    assert_patch(view, "/operations/inspect/components?q=SIGNAL&runtime=dev&status=online")
    assert has_element?(view, ".studio-table [scope=row]", "Signal Runner")
    refute has_element?(view, ".studio-table [scope=row]", "Scheduler")

    view |> element(".studio-tabs a", "Unavailable") |> render_click()
    assert has_element?(view, ".studio-notice", "Runtime unavailable")

    view |> element(".studio-notice a", "Show sample instances") |> render_click()
    assert has_element?(view, "#filters_q[value=SIGNAL]")

    view
    |> form("#studio-instance-filters", filters: %{q: "SIGNAL", status: "offline"})
    |> render_submit()

    assert has_element?(view, ".studio-empty", "No matching instances")
    view |> element(".studio-empty a", "Clear filters") |> render_click()
    assert_patch(view, "/operations/inspect/components?runtime=dev")
    assert has_element?(view, ".studio-table [scope=row]", "Report Agent")
  end

  @tag requirement: "forbidden users are redirected before Studio renders"
  test "redirects forbidden hosts on both initial requests and the connected mount", %{conn: conn} do
    forbidden = init_test_session(conn, studio_test_access: "forbidden")

    assert forbidden |> get("/operations/inspect/components") |> redirected_to() == "/login"

    disconnected = init_test_session(conn, studio_test_access: "disconnect_only")
    response = get(disconnected, "/operations/inspect/components")
    assert html_response(response, 200) =~ "Design components"
    assert {:error, {:redirect, %{to: "/login"}}} = live(response)
  end

  test "rejects invalid router options when the router compiles" do
    for {options, message} <- [
          {~s(csp_nonce_assign_key: "csp_nonce"), ~r/csp_nonce_assign_key/},
          {~s(csp_nonce_assign_key: %{style: "nonce"}), ~r/csp_nonce_assign_key/},
          {~s(jido: MyApp.Jido, partition: :operations), ~r/nonempty partition/}
        ] do
      router = """
      defmodule JidoStudio.MountTest.InvalidRouter#{System.unique_integer([:positive])} do
        use Phoenix.Router
        import JidoStudio.Router
        jido_studio "/studio", #{options}
      end
      """

      assert_raise ArgumentError, message, fn -> Code.compile_string(router) end
    end
  end
end
