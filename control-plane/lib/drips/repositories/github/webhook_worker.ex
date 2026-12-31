defmodule Drips.Repositories.GitHub.WebhookWorker do
  @moduledoc """
  Processes verified GitHub App webhook deliveries asynchronously and idempotently.
  """

  use Oban.Worker,
    queue: :default,
    max_attempts: 5,
    unique: [period: :infinity, keys: [:delivery_id], states: :all]

  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.TokenCache
  alias Drips.Repositories.ProviderConnection

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"event" => "installation", "payload" => payload}})
      when is_map(payload) do
    handle_installation_event(payload)
  end

  def perform(%Oban.Job{}), do: :ok

  defp handle_installation_event(%{"action" => "deleted", "installation" => %{"id" => id}}) do
    external_id = to_string(id)

    with_connection(external_id, fn
      %ProviderConnection{} = connection ->
        with :ok <- Ash.destroy(connection, authorize?: false) do
          TokenCache.evict(external_id)
        end

      nil ->
        TokenCache.evict(external_id)
    end)
  end

  defp handle_installation_event(%{"action" => "suspend", "installation" => %{"id" => id}}) do
    external_id = to_string(id)

    with_connection(external_id, fn
      %ProviderConnection{} = connection ->
        with {:ok, _updated} <- update_connection(connection, %{status: :suspended}) do
          TokenCache.evict(external_id)
        end

      nil ->
        TokenCache.evict(external_id)
    end)
  end

  defp handle_installation_event(%{
         "action" => "unsuspend",
         "installation" => %{"id" => id} = installation
       }) do
    with_connection(to_string(id), fn
      %ProviderConnection{} = connection ->
        attrs =
          installation
          |> GitHub.extract_passive_sync_attrs(connection.provider_metadata)
          |> Map.put(:status, :active)

        with {:ok, _updated} <- update_connection(connection, attrs), do: :ok

      nil ->
        :ok
    end)
  end

  defp handle_installation_event(%{"installation" => %{"id" => id} = installation}) do
    with_connection(to_string(id), fn
      %ProviderConnection{} = connection -> apply_passive_sync(connection, installation)
      nil -> :ok
    end)
  end

  defp handle_installation_event(_payload), do: :ok

  defp apply_passive_sync(connection, installation) do
    attrs = GitHub.extract_passive_sync_attrs(installation, connection.provider_metadata)

    if map_size(attrs) == 0 do
      :ok
    else
      with {:ok, _updated} <- update_connection(connection, attrs), do: :ok
    end
  end

  defp with_connection(external_id, fun) do
    case find_connection(external_id) do
      {:ok, connection_or_nil} -> fun.(connection_or_nil)
      {:error, error} -> {:error, error}
    end
  end

  defp update_connection(connection, attrs) do
    connection
    |> Ash.Changeset.for_update(:update, attrs, authorize?: false)
    |> Ash.update()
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
