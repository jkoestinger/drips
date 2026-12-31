defmodule Drips.Repositories do
  @moduledoc """
  Repositories domain managing external repository platform connections.
  """

  use Ash.Domain, otp_app: :drips, extensions: [AshAdmin.Domain]

  alias Drips.Repositories.GitHub.UninstallWorker
  alias Drips.Repositories.ProviderConnection

  admin do
    show? true
  end

  resources do
    resource Drips.Repositories.ProviderConnection
  end

  @doc """
  Deletes all `ProviderConnection`s belonging to `organization` in the current
  transaction and enqueues best-effort remote uninstall jobs.
  """
  @spec teardown_for_organization(Drips.Organizations.Organization.t()) :: :ok
  def teardown_for_organization(organization) do
    connections =
      ProviderConnection
      |> Ash.read!(tenant: organization, authorize?: false)

    ProviderConnection
    |> Ash.bulk_destroy!(:destroy, %{},
      tenant: organization,
      authorize?: false
    )

    Enum.each(connections, fn
      %ProviderConnection{provider: :github, external_id: installation_id} ->
        %{"installation_id" => installation_id}
        |> UninstallWorker.new()
        |> Oban.insert!()

      _ ->
        :ok
    end)

    :ok
  end
end
