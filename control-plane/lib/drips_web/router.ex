defmodule DripsWeb.Router do
  use DripsWeb, :router

  import Oban.Web.Router
  use AshAuthentication.Phoenix.Router

  import AshAuthentication.Plug.Helpers

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {DripsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :load_from_session
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug :load_from_bearer
    plug :set_actor, :user
  end

  pipeline :webhook do
    plug :accepts, ["json"]
  end

  pipeline :organization do
    plug DripsWeb.Plugs.LoadOrganization
  end

  scope "/", DripsWeb do
    pipe_through :browser

    get "/", PageController, :home

    # Remove these if you'd like to use your own authentication views
    sign_in_route path: "/-/sign-in",
                  register_path: "/-/register",
                  reset_path: "/-/reset",
                  auth_routes_prefix: "/-/auth",
                  on_mount: [{DripsWeb.LiveUserAuth, :live_no_user}],
                  overrides: [DripsWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]
  end

  scope "/-", DripsWeb do
    pipe_through :browser

    get "/providers/github/callback", GitHubCallbackController, :callback

    auth_routes AuthController, Drips.Accounts.User, path: "/auth"

    sign_out_route AuthController, "/sign-out",
      overrides: [DripsWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]

    # Remove this if you do not want to use the reset password feature
    reset_route auth_routes_prefix: "/auth",
                overrides: [DripsWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]

    # Remove this if you do not use the confirmation strategy
    confirm_route Drips.Accounts.User, :confirm_new_user,
      auth_routes_prefix: "/auth",
      overrides: [DripsWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]

    # Remove this if you do not use the magic link strategy.
    magic_sign_in_route(Drips.Accounts.User, :magic_link,
      auth_routes_prefix: "/auth",
      overrides: [DripsWeb.AuthOverrides, AshAuthentication.Phoenix.Overrides.Default]
    )
  end

  scope "/-", DripsWeb do
    pipe_through :webhook

    post "/webhooks/github", GitHubWebhookController, :create
  end

  # Other scopes may use custom stacks.
  # scope "/api", DripsWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:drips, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/-/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: DripsWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end

    scope "/-" do
      pipe_through :browser

      oban_dashboard("/oban")
    end
  end

  if Application.compile_env(:drips, :dev_routes) do
    import AshAdmin.Router

    scope "/-/admin" do
      pipe_through :browser

      ash_admin "/"
    end
  end

  scope "/:org_slug", DripsWeb do
    pipe_through [:browser, :organization]

    ash_authentication_live_session :organization_routes,
      on_mount: [
        {DripsWeb.LiveUserAuth, :live_user_required},
        {DripsWeb.LiveOrganizationAuth, :require_organization}
      ] do
      live "/settings/connections", ConnectionsLive
    end
  end
end
