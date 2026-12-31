defmodule Drips.Repositories.GitHub.UninstallWorker do
  @moduledoc """
  Best-effort Oban worker that uninstalls a GitHub App installation and evicts
  any cached installation token after its owning Organization is destroyed.

  If the installation has since been reconnected to a `ProviderConnection`,
  the job exits cleanly as a no-op without evicting or calling GitHub.
  """

  use Oban.Worker, queue: :default, max_attempts: 5

  alias Drips.Repositories.GitHub.Client
  alias Drips.Repositories.GitHub.TokenCache
  alias Drips.Repositories.ProviderConnection

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"installation_id" => installation_id}}) do
    external_id = to_string(installation_id)

    case find_connection(external_id) do
      {:ok, %ProviderConnection{}} ->
        :ok

      {:ok, nil} ->
        TokenCache.evict(external_id)
        Client.delete_installation(external_id)

      {:error, error} ->
        {:error, error}
    end
  end

  defp find_connection(external_id) do
    ProviderConnection
    |> Ash.Query.for_read(:by_provider_and_external_id, %{
      provider: :github,
      external_id: external_id
    })
    |> Ash.read_one(authorize?: false)
  end
end
