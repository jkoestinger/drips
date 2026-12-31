defmodule DripsWeb.Plugs.LoadOrganizationTest do
  use DripsWeb.ConnCase, async: true

  alias Drips.AccountsFixtures
  alias Drips.OrganizationsFixtures
  alias DripsWeb.Plugs.LoadOrganization

  defp build_org_conn(path, org_slug, current_user) do
    build_conn(:get, path)
    |> Plug.Conn.fetch_query_params()
    |> Phoenix.Controller.accepts(["html"])
    |> Plug.Conn.assign(:current_user, current_user)
    |> Map.put(:path_params, %{"org_slug" => org_slug})
  end

  describe "LoadOrganization plug" do
    test "redirects unauthenticated requests to /-/sign-in without checking org_slug" do
      # Given
      conn = build_org_conn("/nonexistent-org/projects", "nonexistent-org", nil)

      # When
      conn = LoadOrganization.call(conn, LoadOrganization.init([]))

      # Then
      assert conn.halted
      assert redirected_to(conn) == "/-/sign-in"
    end

    test "assigns current_organization, current_membership, and Ash tenant for authenticated member" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))
      conn = build_org_conn("/acme/projects", "acme", owner)

      # When
      conn = LoadOrganization.call(conn, LoadOrganization.init([]))

      # Then
      refute conn.halted
      assert conn.assigns.current_organization.id == org.id
      assert conn.assigns.current_membership.user_id == owner.id
      assert conn.assigns.current_membership.organization_id == org.id
      assert conn.assigns.current_membership.role == :owner
      assert Ash.PlugHelpers.get_tenant(conn).id == org.id
    end

    test "returns 404 Not Found for unknown org_slug when authenticated" do
      # Given
      user = Ash.Generator.generate(AccountsFixtures.user())
      conn = build_org_conn("/does-not-exist/projects", "does-not-exist", user)

      # When
      conn = LoadOrganization.call(conn, LoadOrganization.init([]))

      # Then
      assert conn.halted
      assert conn.status == 404
    end

    test "returns 404 Not Found when authenticated user is not a member of the organization" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      outsider = Ash.Generator.generate(AccountsFixtures.user())

      _org =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(actor: owner, slug: "secret-org")
        )

      conn = build_org_conn("/secret-org/projects", "secret-org", outsider)

      # When
      conn = LoadOrganization.call(conn, LoadOrganization.init([]))

      # Then
      assert conn.halted
      assert conn.status == 404
    end
  end
end
