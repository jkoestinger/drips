defmodule DripsWeb.GitHubCallbackControllerTest do
  use DripsWeb.ConnCase, async: false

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

  defp stub_github_installation(installation_id, attrs \\ %{}) do
    account =
      Map.merge(
        %{"id" => 77_001, "login" => "acme-gh", "type" => "Organization"},
        Map.get(attrs, "account", %{})
      )

    installation =
      Map.merge(
        %{
          "id" => String.to_integer(installation_id),
          "account" => account,
          "repository_selection" => "selected",
          "html_url" =>
            "https://github.com/organizations/#{account["login"]}/settings/installations/#{installation_id}"
        },
        Map.delete(attrs, "account")
      )

    Req.Test.stub(GitHub, fn conn ->
      case {conn.method, conn.request_path} do
        {"POST", "/login/oauth/access_token"} ->
          Req.Test.json(conn, %{"access_token" => "ghu_temp_token"})

        {"GET", "/user/installations"} ->
          Req.Test.json(conn, %{
            "total_count" => 1,
            "installations" => [%{"id" => String.to_integer(installation_id)}]
          })

        {"GET", "/app/installations/" <> ^installation_id} ->
          Req.Test.json(conn, installation)
      end
    end)
  end

  describe "GET /-/providers/github/callback" do
    test "redirects unauthenticated requests to /-/sign-in", %{conn: conn} do
      # When
      conn = get(conn, ~p"/-/providers/github/callback?state=abc&installation_id=123&code=xyz")

      # Then
      assert redirected_to(conn) == ~p"/-/sign-in"
    end

    test "creates a ProviderConnection and redirects to org connections settings", %{conn: conn} do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))
      state = GitHub.sign_install_state(owner, org)
      stub_github_installation("42001")

      # When
      conn =
        conn
        |> log_in_user(owner)
        |> get(
          ~p"/-/providers/github/callback?state=#{state}&installation_id=42001&code=oauth_code&setup_action=install"
        )

      # Then
      assert redirected_to(conn) == ~p"/acme/settings/connections"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "acme-gh"

      [connection] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert connection.provider == :github
      assert connection.external_id == "42001"
      assert connection.external_account_id == "77001"
      assert connection.account_name == "acme-gh"
      assert connection.account_type == :organization
      assert connection.status == :active
      assert connection.provider_metadata["repository_selection"] == "selected"

      assert connection.provider_metadata["html_url"] ==
               "https://github.com/organizations/acme-gh/settings/installations/42001"
    end

    test "upserts and refreshes metadata when re-installing the same installation in the same org",
         %{conn: conn} do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))

      existing =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "42002",
            account_name: "old-name",
            status: :suspended
          )
        )

      state = GitHub.sign_install_state(owner, org)

      stub_github_installation("42002", %{
        "account" => %{"id" => 88_002, "login" => "new-name", "type" => "User"},
        "repository_selection" => "all"
      })

      # When
      conn =
        conn
        |> log_in_user(owner)
        |> get(
          ~p"/-/providers/github/callback?state=#{state}&installation_id=42002&code=oauth_code"
        )

      # Then
      assert redirected_to(conn) == ~p"/acme/settings/connections"

      [refreshed] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert refreshed.id == existing.id
      assert refreshed.account_name == "new-name"
      assert refreshed.account_type == :user
      assert refreshed.external_account_id == "88002"
      assert refreshed.status == :active
      assert refreshed.provider_metadata["repository_selection"] == "all"
    end

    test "rejects cross-org installation_id conflict without leaking the owning org", %{
      conn: conn
    } do
      # Given
      owner_a = Ash.Generator.generate(AccountsFixtures.user())
      owner_b = Ash.Generator.generate(AccountsFixtures.user())

      org_a =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(
            actor: owner_a,
            name: "Secret Owning Org",
            slug: "secret-owning-org"
          )
        )

      org_b =
        Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_b, slug: "beta"))

      _existing =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org_a, external_id: "42003")
        )

      state = GitHub.sign_install_state(owner_b, org_b)
      stub_github_installation("42003")

      # When
      conn =
        conn
        |> log_in_user(owner_b)
        |> get(
          ~p"/-/providers/github/callback?state=#{state}&installation_id=42003&code=oauth_code"
        )

      # Then
      assert redirected_to(conn) == ~p"/beta/settings/connections"
      error_flash = Phoenix.Flash.get(conn.assigns.flash, :error)
      assert error_flash =~ "already connected"
      refute error_flash =~ "Secret Owning Org"
      refute error_flash =~ "secret-owning-org"

      assert Ash.read!(ProviderConnection, tenant: org_b, actor: owner_b) == []
      assert length(Ash.read!(ProviderConnection, tenant: org_a, actor: owner_a)) == 1
    end

    test "handles setup_action=request with informational flash and no connection created", %{
      conn: conn
    } do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))
      state = GitHub.sign_install_state(owner, org)

      # When
      conn =
        conn
        |> log_in_user(owner)
        |> get(~p"/-/providers/github/callback?state=#{state}&setup_action=request")

      # Then
      assert redirected_to(conn) == ~p"/acme/settings/connections"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "approve"
      assert Ash.read!(ProviderConnection, tenant: org, actor: owner) == []
    end

    test "rejects missing, tampered, expired state, mismatched user, and member role", %{
      conn: conn
    } do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      other_user = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))

      _member_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      owner_state = GitHub.sign_install_state(owner, org)
      member_state = GitHub.sign_install_state(member, org)

      expired_state =
        Plug.Crypto.sign(
          DripsWeb.Endpoint.config(:secret_key_base),
          "github_install_state",
          %{user_id: owner.id, organization_id: org.id},
          signed_at: System.system_time(:second) - 3600
        )

      # When
      missing_conn =
        conn
        |> log_in_user(owner)
        |> get(~p"/-/providers/github/callback?installation_id=42004&code=abc")

      tampered_conn =
        build_conn()
        |> log_in_user(owner)
        |> get(~p"/-/providers/github/callback?state=tampered&installation_id=42004&code=abc")

      expired_conn =
        build_conn()
        |> log_in_user(owner)
        |> get(
          ~p"/-/providers/github/callback?state=#{expired_state}&installation_id=42004&code=abc"
        )

      mismatched_conn =
        build_conn()
        |> log_in_user(other_user)
        |> get(
          ~p"/-/providers/github/callback?state=#{owner_state}&installation_id=42004&code=abc"
        )

      member_conn =
        build_conn()
        |> log_in_user(member)
        |> get(
          ~p"/-/providers/github/callback?state=#{member_state}&installation_id=42004&code=abc"
        )

      # Then
      for resp_conn <- [missing_conn, tampered_conn, expired_conn, mismatched_conn, member_conn] do
        assert redirected_to(resp_conn) == ~p"/"
        assert Phoenix.Flash.get(resp_conn.assigns.flash, :error) =~ "Connections settings"
      end

      assert Ash.read!(ProviderConnection, tenant: org, actor: owner) == []
    end

    test "rejects callback when GitHub OAuth installation verification fails", %{conn: conn} do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))
      state = GitHub.sign_install_state(owner, org)

      Req.Test.stub(GitHub, fn req_conn ->
        case {req_conn.method, req_conn.request_path} do
          {"POST", "/login/oauth/access_token"} ->
            Req.Test.json(req_conn, %{"access_token" => "ghu_temp_token"})

          {"GET", "/user/installations"} ->
            Req.Test.json(req_conn, %{"total_count" => 0, "installations" => []})
        end
      end)

      # When
      conn =
        conn
        |> log_in_user(owner)
        |> get(
          ~p"/-/providers/github/callback?state=#{state}&installation_id=42005&code=oauth_code"
        )

      # Then
      assert redirected_to(conn) == ~p"/acme/settings/connections"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "verify"
      assert Ash.read!(ProviderConnection, tenant: org, actor: owner) == []
    end

    test "persists :suspended status when the GitHub installation has suspended_at set", %{
      conn: conn
    } do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))
      state = GitHub.sign_install_state(owner, org)

      stub_github_installation("42006", %{
        "suspended_at" => "2026-05-01T00:00:00Z"
      })

      # When
      conn =
        conn
        |> log_in_user(owner)
        |> get(
          ~p"/-/providers/github/callback?state=#{state}&installation_id=42006&code=oauth_code"
        )

      # Then
      assert redirected_to(conn) == ~p"/acme/settings/connections"
      [connection] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert connection.external_id == "42006"
      assert connection.status == :suspended
    end
  end
end
