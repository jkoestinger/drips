defmodule Drips.Repositories.ProviderConnection do
  @moduledoc """
  An Organization's authenticated link to an external repository platform
  (such as a GitHub App installation).
  """

  use Ash.Resource,
    otp_app: :drips,
    domain: Drips.Repositories,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Drips.Resource.Base]

  alias Drips.Repositories.AccountType
  alias Drips.Repositories.ConnectionStatus
  alias Drips.Repositories.GitHub.Client, as: GitHubClient
  alias Drips.Repositories.GitHub.TokenCache, as: GitHubTokenCache
  alias Drips.Repositories.Provider
  alias Drips.Repositories.ProviderConnection.Checks.CanManageProviderConnection

  postgres do
    table "provider_connections"
    repo Drips.Repo

    custom_indexes do
      index [:organization_id]
    end
  end

  base do
    global? true
  end

  actions do
    defaults [:read, :destroy]

    read :by_provider_and_external_id do
      get_by [:provider, :external_id]
    end

    create :create do
      primary? true

      accept [
        :provider,
        :external_id,
        :external_account_id,
        :account_name,
        :account_type,
        :status,
        :installed_at,
        :provider_metadata
      ]
    end

    update :update do
      primary? true

      accept [
        :external_account_id,
        :account_name,
        :account_type,
        :status,
        :installed_at,
        :provider_metadata
      ]
    end

    destroy :disconnect do
      require_atomic? false

      change before_action(fn changeset, _context ->
               case changeset.data do
                 %{provider: :github, external_id: installation_id} ->
                   case GitHubClient.delete_installation(installation_id) do
                     :ok ->
                       changeset

                     {:error, reason} ->
                       Ash.Changeset.add_error(
                         changeset,
                         "Failed to uninstall GitHub App installation: #{inspect(reason)}"
                       )
                   end

                 _ ->
                   changeset
               end
             end)

      change after_action(fn _changeset, record, _context ->
               if record.provider == :github do
                 GitHubTokenCache.evict(record.external_id)
               end

               {:ok, record}
             end)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(
                     not is_nil(^tenant()) and
                       exists(organization.memberships, user_id == ^actor(:id))
                   )
    end

    policy action(:create) do
      authorize_if CanManageProviderConnection
    end

    policy action([:update, :disconnect]) do
      authorize_if expr(
                     not is_nil(^tenant()) and
                       exists(
                         organization.memberships,
                         user_id == ^actor(:id) and role in [:owner, :admin]
                       )
                   )
    end
  end

  attributes do
    attribute :provider, Provider do
      allow_nil? false
      public? true
    end

    attribute :external_id, :string do
      allow_nil? false
      public? true
    end

    attribute :external_account_id, :string do
      allow_nil? false
      public? true
    end

    attribute :account_name, :string do
      allow_nil? false
      public? true
    end

    attribute :account_type, AccountType do
      allow_nil? false
      public? true
    end

    attribute :status, ConnectionStatus do
      allow_nil? false
      default :active
      public? true
    end

    attribute :installed_at, :utc_datetime_usec do
      allow_nil? false
      public? true
    end

    attribute :provider_metadata, :map do
      allow_nil? false
      default %{}
      public? true
    end
  end

  identities do
    identity :unique_provider_external_id, [:provider, :external_id] do
      all_tenants? true
    end
  end
end
