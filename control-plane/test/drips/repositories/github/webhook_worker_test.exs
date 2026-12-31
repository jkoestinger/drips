defmodule Drips.Repositories.GitHub.WebhookWorkerTest do
  use Drips.DataCase, async: false
  use Oban.Testing, repo: Drips.Repo

  alias Drips.AccountsFixtures
  alias Drips.GitHubTestHelpers
  alias Drips.OrganizationsFixtures
  alias Drips.Repositories.GitHub.TokenCache
  alias Drips.Repositories.GitHub.WebhookWorker
  alias Drips.Repositories.ProviderConnection
  alias Drips.RepositoriesFixtures

  setup do
    GitHubTestHelpers.configure_github_app()
    TokenCache.clear()
    :ok
  end

  describe "installation webhook handling" do
    test "suspend transitions status to :suspended and evicts cached installation token" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "5001",
            status: :active
          )
        )

      counter = GitHubTestHelpers.seed_cached_token("5001")

      # When
      result =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-suspend",
          "event" => "installation",
          "payload" => %{
            "action" => "suspend",
            "installation" => %{"id" => 5001}
          }
        })

      # Then
      assert result == :ok
      [updated] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert updated.id == connection.id
      assert updated.status == :suspended

      # Cache was evicted so next get_token mints a fresh token
      {:ok, "ghs_token_2"} = TokenCache.get_token("5001")
      assert Agent.get(counter, & &1) == 2
    end

    test "unsuspend transitions status to :active and passively syncs account_name and metadata" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "5002",
            account_name: "old-org",
            status: :suspended
          )
        )

      # When
      result =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-unsuspend",
          "event" => "installation",
          "payload" => %{
            "action" => "unsuspend",
            "installation" => %{
              "id" => 5002,
              "account" => %{"id" => 999, "login" => "renamed-org", "type" => "Organization"},
              "repository_selection" => "all",
              "html_url" =>
                "https://github.com/organizations/renamed-org/settings/installations/5002"
            }
          }
        })

      # Then
      assert result == :ok
      [updated] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert updated.id == connection.id
      assert updated.status == :active
      assert updated.account_name == "renamed-org"
      assert updated.provider_metadata["repository_selection"] == "all"

      assert updated.provider_metadata["html_url"] ==
               "https://github.com/organizations/renamed-org/settings/installations/5002"
    end

    test "deleted hard-deletes the ProviderConnection and evicts cached installation token" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(tenant: org, external_id: "5003")
        )

      counter = GitHubTestHelpers.seed_cached_token("5003")

      # When
      result =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-delete",
          "event" => "installation",
          "payload" => %{
            "action" => "deleted",
            "installation" => %{"id" => 5003}
          }
        })

      # Then
      assert result == :ok
      assert Ash.read!(ProviderConnection, tenant: org, actor: owner) == []
      {:ok, "ghs_token_2"} = TokenCache.get_token("5003")
      assert Agent.get(counter, & &1) == 2
    end

    test "new_permissions_accepted passively syncs account_name and provider_metadata" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "5004",
            account_name: "before-sync",
            provider_metadata: %{"repository_selection" => "selected"}
          )
        )

      # When
      result =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-perms",
          "event" => "installation",
          "payload" => %{
            "action" => "new_permissions_accepted",
            "installation" => %{
              "id" => 5004,
              "account" => %{"id" => 999, "login" => "after-sync", "type" => "Organization"},
              "repository_selection" => "all",
              "html_url" =>
                "https://github.com/organizations/after-sync/settings/installations/5004"
            }
          }
        })

      # Then
      assert result == :ok
      [updated] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert updated.account_name == "after-sync"
      assert updated.provider_metadata["repository_selection"] == "all"
    end

    test "passively syncs provider_metadata when installation payload omits account map" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _connection =
        Ash.Generator.generate(
          RepositoriesFixtures.provider_connection(
            tenant: org,
            external_id: "5005",
            account_name: "unchanged-org",
            provider_metadata: %{
              "repository_selection" => "selected",
              "html_url" =>
                "https://github.com/organizations/unchanged-org/settings/installations/5005"
            }
          )
        )

      # When
      result =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-meta-only",
          "event" => "installation",
          "payload" => %{
            "action" => "new_permissions_accepted",
            "installation" => %{
              "id" => 5005,
              "repository_selection" => "all"
            }
          }
        })

      # Then
      assert result == :ok
      [updated] = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert updated.account_name == "unchanged-org"
      assert updated.provider_metadata["repository_selection"] == "all"

      assert updated.provider_metadata["html_url"] ==
               "https://github.com/organizations/unchanged-org/settings/installations/5005"
    end

    test "succeeds cleanly as no-op for unknown events and unconnected installation_ids" do
      # When
      unknown_event =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-unknown",
          "event" => "ping",
          "payload" => %{"zen" => "Keep it logically awesome."}
        })

      unconnected_delete =
        perform_job(WebhookWorker, %{
          "delivery_id" => "del-unconnected",
          "event" => "installation",
          "payload" => %{
            "action" => "deleted",
            "installation" => %{"id" => 999_999}
          }
        })

      # Then
      assert unknown_event == :ok
      assert unconnected_delete == :ok
    end
  end
end
