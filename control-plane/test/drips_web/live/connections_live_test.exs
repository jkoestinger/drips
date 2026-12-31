defmodule DripsWeb.ConnectionsLiveTest do
  use DripsWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Drips.AccountsFixtures
  alias Drips.GitHubTestHelpers
  alias Drips.OrganizationsFixtures
  alias Drips.Repositories.GitHub
  alias Drips.Repositories.ProviderConnection
  alias Drips.RepositoriesFixtures

  setup do
    GitHubTestHelpers.configure_github_app()
    :ok
  end

  defp create_org_with_members do
    owner = Ash.Generator.generate(AccountsFixtures.user())
    admin = Ash.Generator.generate(AccountsFixtures.user())
    member = Ash.Generator.generate(AccountsFixtures.user())
    org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))

    _admin_m =
      Ash.Generator.generate(
        OrganizationsFixtures.membership(tenant: org, user_id: admin.id, role: :admin)
      )

    _member_m =
      Ash.Generator.generate(
        OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
      )

    %{owner: owner, admin: admin, member: member, org: org}
  end

  describe "/:org_slug/settings/connections" do
    test "owner sees connections with Connect GitHub, Configure on GitHub, and Disconnect controls",
         %{conn: conn} do
      # Given
      %{owner: owner, org: org} = create_org_with_members()

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "8001",
            account_name: "acme-github",
            account_type: :organization,
            status: :active,
            provider_metadata: %{
              "repository_selection" => "selected",
              "html_url" =>
                "https://github.com/organizations/acme-github/settings/installations/8001"
            }
          )
        )

      # When
      {:ok, view, _html} =
        conn
        |> log_in_user(owner)
        |> live(~p"/acme/settings/connections")

      # Then
      row_selector = "#connections-#{connection.id}"
      assert has_element?(view, row_selector, "acme-github")
      assert has_element?(view, row_selector, "GitHub")
      assert has_element?(view, row_selector, "Organization")
      assert has_element?(view, row_selector, "Active")
      assert has_element?(view, "#connect-github-button:not([disabled])")
      assert has_element?(view, "#connection-configure-#{connection.id}")
      assert has_element?(view, "#connection-disconnect-#{connection.id}")
      refute has_element?(view, "#github-unconfigured-notice")
    end

    test "does not render Configure on GitHub link for non-https html_url values", %{conn: conn} do
      # Given
      %{owner: owner, org: org} = create_org_with_members()

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "8004",
            account_name: "acme-unsafe-url",
            provider_metadata: %{
              "html_url" => "javascript:alert(1)"
            }
          )
        )

      # When
      {:ok, view, _html} =
        conn
        |> log_in_user(owner)
        |> live(~p"/acme/settings/connections")

      # Then
      assert has_element?(view, "#connections-#{connection.id}", "acme-unsafe-url")
      refute has_element?(view, "#connection-configure-#{connection.id}")
    end

    test "owner can initiate Connect GitHub redirect with signed state", %{conn: conn} do
      # Given
      %{owner: owner, org: org} = create_org_with_members()

      {:ok, view, _html} =
        conn
        |> log_in_user(owner)
        |> live(~p"/acme/settings/connections")

      # When
      result =
        view
        |> element("#connect-github-button")
        |> render_click()

      # Then
      assert {:error, {:redirect, %{to: redirect_url}}} = result

      assert String.starts_with?(
               redirect_url,
               "https://github.com/apps/drips-ci/installations/new?state="
             )

      %URI{query: query} = URI.parse(redirect_url)
      %{"state" => state} = URI.decode_query(query)

      assert {:ok, %{user_id: user_id, organization_id: org_id}} =
               GitHub.verify_install_state(state)

      assert user_id == owner.id
      assert org_id == org.id
    end

    test "admin can disconnect a connection from the UI", %{conn: conn} do
      # Given
      %{admin: admin, org: org} = create_org_with_members()

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "8002",
            account_name: "acme-to-disconnect"
          )
        )

      Req.Test.stub(GitHub, fn req_conn ->
        assert req_conn.method == "DELETE"
        assert req_conn.request_path == "/app/installations/8002"
        Plug.Conn.send_resp(req_conn, 204, "")
      end)

      {:ok, view, _html} =
        conn
        |> log_in_user(admin)
        |> live(~p"/acme/settings/connections")

      # When
      view
      |> element("#connection-disconnect-#{connection.id}")
      |> render_click()

      # Then
      refute has_element?(view, "#connection-disconnect-#{connection.id}")
      assert Ash.read!(ProviderConnection, tenant: org, actor: admin) == []
    end

    test "member sees read-only list without Connect, Configure, or Disconnect controls", %{
      conn: conn
    } do
      # Given
      %{member: member, org: org} = create_org_with_members()

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "8003",
            account_name: "acme-readonly",
            status: :suspended
          )
        )

      # When
      {:ok, view, _html} =
        conn
        |> log_in_user(member)
        |> live(~p"/acme/settings/connections")

      # Then
      row_selector = "#connections-#{connection.id}"
      assert has_element?(view, row_selector, "acme-readonly")
      assert has_element?(view, row_selector, "Suspended")
      refute has_element?(view, "#connect-github-button")
      refute has_element?(view, "#connection-configure-#{connection.id}")
      refute has_element?(view, "#connection-disconnect-#{connection.id}")
    end

    test "renders explicit unconfigured state with disabled connect button when GitHub App is not configured",
         %{conn: conn} do
      # Given
      Application.delete_env(:drips, GitHub)
      %{owner: owner} = create_org_with_members()

      # When
      {:ok, view, _html} =
        conn
        |> log_in_user(owner)
        |> live(~p"/acme/settings/connections")

      # Then
      assert has_element?(view, "#github-unconfigured-notice", "GitHub App is not configured")
      assert has_element?(view, "#connect-github-button[disabled]")
    end
  end
end
