import Config

config :drips, Oban, testing: :manual
config :drips, token_signing_secret: "yCvklob9MB/8kmP77ynA/45+RI+YOQuJ"
config :bcrypt_elixir, log_rounds: 1

config :ash,
  policies: [show_policy_breakdowns?: true],
  keyset_signing_secret: "reJstRWtszMJTPc/HVvsz9vGxxjKM0DYZ/1MLFIjoLg",
  disable_async?: true

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :drips, Drips.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "drips_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :drips, DripsWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "R+SZhAJm+lixkEHEX5arfNEauSdFms8BpltlcRW7O4Bx7ydgghZwV5T+ChHjJT9o",
  server: false

# In test we don't send emails
config :drips, Drips.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
