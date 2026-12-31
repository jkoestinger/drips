defmodule DripsWeb.Plugs.LoadOrganization do
  @moduledoc """
  Plug for `/:org_slug/...` routes.

  Requires an authenticated `:current_user` first (redirecting to `/-/sign-in`
  without checking `:org_slug`), then resolves `:org_slug` to an `Organization`
  and `Membership`, assigns `:current_organization` and `:current_membership`,
  and sets the Ash tenant via `Ash.PlugHelpers.set_tenant/2`.

  Returns `404 Not Found` for both unknown slugs and non-member organizations.
  """

  @behaviour Plug

  import Phoenix.Controller
  import Plug.Conn

  use DripsWeb, :verified_routes

  alias Drips.Accounts.User
  alias DripsWeb.OrganizationResolver

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%{assigns: %{current_user: %User{} = user}} = conn, _opts) do
    org_slug = conn.path_params["org_slug"] || conn.params["org_slug"]

    case OrganizationResolver.resolve(org_slug, user) do
      {:ok, org, membership} ->
        conn
        |> assign(:current_organization, org)
        |> assign(:current_membership, membership)
        |> Ash.PlugHelpers.set_tenant(org)

      :error ->
        conn
        |> put_status(:not_found)
        |> put_view(html: DripsWeb.ErrorHTML, json: DripsWeb.ErrorJSON)
        |> render(:"404")
        |> halt()
    end
  end

  def call(conn, _opts) do
    conn
    |> redirect(to: ~p"/-/sign-in")
    |> halt()
  end
end
