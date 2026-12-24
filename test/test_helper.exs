Application.put_env(:jido_studio, JidoStudio.TestEndpoint,
  url: [host: "localhost"],
  secret_key_base: String.duplicate("a", 64),
  server: false,
  live_view: [signing_salt: "studio-test-salt"]
)

{:ok, _pid} = JidoStudio.TestEndpoint.start_link()

ExUnit.start()
