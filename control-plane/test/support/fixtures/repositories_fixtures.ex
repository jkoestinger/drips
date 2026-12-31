defmodule Drips.RepositoriesFixtures do
  @moduledoc false

  use Ash.Generator

  alias Drips.Repositories.ProviderConnection

  def provider_connection(opts \\ []) do
    {tenant, opts} = Keyword.pop!(opts, :tenant)
    {actor, overrides} = Keyword.pop(opts, :actor)

    changeset_generator(
      ProviderConnection,
      :create,
      defaults: [
        provider: :github,
        external_id: sequence(:installation_id, &"#{100_000 + &1}"),
        external_account_id: sequence(:external_account_id, &"#{900_000 + &1}"),
        account_name: sequence(:account_name, &"github-org-#{&1}"),
        account_type: :organization,
        status: :active,
        installed_at: DateTime.utc_now(),
        provider_metadata: %{
          "repository_selection" => "selected",
          "html_url" => "https://github.com/organizations/github-org/settings/installations/1"
        }
      ],
      overrides: overrides,
      tenant: tenant,
      actor: actor,
      authorize?: not is_nil(actor)
    )
  end
end
