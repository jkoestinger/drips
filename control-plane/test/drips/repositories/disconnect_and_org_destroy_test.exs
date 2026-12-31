defmodule Drips.Repositories.DisconnectAndOrgDestroyTest do
  use Drips.DataCase, async: false
  use Oban.Testing, repo: Drips.Repo

  alias Drips.AccountsFixtures
  alias Drips.GitHubTestHelpers
  alias Drips.OrganizationsFixtures
  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.TokenCache
  alias Drips.Repositories.GitHub.UninstallWorker
  alias Drips.Repositories.ProviderConnection
  alias Drips.RepositoriesFixtures

  setup do
    GitHubTestHelpers.configure_github_app()
    TokenCache.clear()
    :ok
  end

  describe "ProviderConnection :disconnect action" do
    test "calls GitHub DELETE, evicts cached token, and hard-deletes the connection" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "6001")
        )

      _counter = GitHubTestHelpers.seed_cached_token("6001")
      delete_called = start_supervised!({Agent, fn -> false end}, id: :delete_called)
      mint_counter = start_supervised!({Agent, fn -> 0 end}, id: :mint_counter)
      expires_at = DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)

      Req.Test.stub(GitHub, fn conn ->
        case {conn.method, conn.request_path} do
          {"DELETE", "/app/installations/6001"} ->
            Agent.update(delete_called, fn _ -> true end)
            Plug.Conn.send_resp(conn, 204, "")

          {"POST", "/app/installations/6001/access_tokens"} ->
            Agent.update(mint_counter, &(&1 + 1))

            Req.Test.json(conn, %{
              "token" => "ghs_fresh_after_evict",
              "expires_at" => DateTime.to_iso8601(expires_at)
            })
        end
      end)

      # When
      result = Ash.destroy(connection, action: :disconnect, tenant: org, actor: owner)

      # Then
      assert result == :ok
      assert Agent.get(delete_called, & &1) == true
      assert Ash.read!(ProviderConnection, tenant: org, actor: owner) == []

      # Token was evicted from cache
      {:ok, "ghs_fresh_after_evict"} = TokenCache.get_token("6001")
      assert Agent.get(mint_counter, & &1) == 1
    end

    test "ignores 404 from GitHub when disconnecting an already-uninstalled connection" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "6002")
        )

      Req.Test.stub(GitHub, fn conn ->
        assert conn.method == "DELETE"
        assert conn.request_path == "/app/installations/6002"
        Plug.Conn.send_resp(conn, 404, ~s({"message":"Not Found"}))
      end)

      # When
      result = Ash.destroy(connection, action: :disconnect, tenant: org, actor: owner)

      # Then
      assert result == :ok
      assert Ash.read!(ProviderConnection, tenant: org, actor: owner) == []
    end

    test "forbids member from disconnecting without calling GitHub API" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _member_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "6003")
        )

      api_called = start_supervised!({Agent, fn -> false end})

      Req.Test.stub(GitHub, fn conn ->
        Agent.update(api_called, fn _ -> true end)
        Plug.Conn.send_resp(conn, 204, "")
      end)

      # When
      result = Ash.destroy(connection, action: :disconnect, tenant: org, actor: member)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = result
      assert Agent.get(api_called, & &1) == false
      assert length(Ash.read!(ProviderConnection, tenant: org, actor: owner)) == 1
    end

    test "keeps connection and cached token intact when GitHub DELETE returns 500" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "6004")
        )

      _counter = GitHubTestHelpers.seed_cached_token("6004")

      Req.Test.stub(GitHub, fn conn ->
        assert conn.method == "DELETE"
        assert conn.request_path == "/app/installations/6004"
        Plug.Conn.send_resp(conn, 500, ~s({"message":"Internal Server Error"}))
      end)

      # When
      result = Ash.destroy(connection, action: :disconnect, tenant: org, actor: owner)

      # Then
      assert {:error, _error} = result
      assert [remaining] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert remaining.id == connection.id
      assert {:ok, "ghs_token_1"} = TokenCache.get_token("6004")
    end
  end

  describe "Organization destroy with ProviderConnections" do
    test "deletes local ProviderConnections in-transaction and enqueues best-effort uninstall Oban jobs" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _conn_1 =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "7001")
        )

      _conn_2 =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "7002")
        )

      # When
      result = Ash.destroy(org, actor: owner)

      # Then
      assert result == :ok
      assert Ash.read!(ProviderConnection, authorize?: false) == []

      jobs = all_enqueued(worker: UninstallWorker)
      assert MapSet.new(jobs, & &1.args["installation_id"]) == MapSet.new(["7001", "7002"])
    end

    test "UninstallWorker calls GitHub DELETE (ignoring 404) and evicts cached token" do
      # Given
      _counter = GitHubTestHelpers.seed_cached_token("7003")
      delete_calls = start_supervised!({Agent, fn -> 0 end}, id: :delete_calls)

      Req.Test.stub(GitHub, fn conn ->
        assert conn.method == "DELETE"
        assert conn.request_path == "/app/installations/7003"
        count = Agent.get_and_update(delete_calls, &{&1 + 1, &1 + 1})

        if count == 1 do
          Plug.Conn.send_resp(conn, 204, "")
        else
          Plug.Conn.send_resp(conn, 404, ~s({"message":"Not Found"}))
        end
      end)

      # When
      res_1 = perform_job(UninstallWorker, %{"installation_id" => "7003"})
      res_2 = perform_job(UninstallWorker, %{"installation_id" => "7003"})

      # Then
      assert res_1 == :ok
      assert res_2 == :ok
      assert Agent.get(delete_calls, & &1) == 2
    end

    test "UninstallWorker is a no-op if the installation has been reconnected to a ProviderConnection" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _reconnected =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "7004")
        )

      _counter = GitHubTestHelpers.seed_cached_token("7004")
      api_called = start_supervised!({Agent, fn -> false end}, id: :uninstall_noop_called)

      Req.Test.stub(GitHub, fn conn ->
        Agent.update(api_called, fn _ -> true end)
        Plug.Conn.send_resp(conn, 204, "")
      end)

      # When
      result = perform_job(UninstallWorker, %{"installation_id" => "7004"})

      # Then
      assert result == :ok
      assert Agent.get(api_called, & &1) == false
      assert {:ok, "ghs_token_1"} = TokenCache.get_token("7004")
    end
  end
end
