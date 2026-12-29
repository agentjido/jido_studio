import Config

config :logger, level: :warning

# Timeout tests wait for the full read timeout, so keep it short.
config :jido_studio, read_timeout: 200
