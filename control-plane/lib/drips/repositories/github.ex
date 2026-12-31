defmodule Drips.Repositories.GitHub do
  @moduledoc """
  Instance-level GitHub App configuration and helpers.
  """

  @required_keys [:app_id, :app_slug, :client_id, :client_secret, :private_key, :webhook_secret]
  @install_state_salt "github_install_state"
  @install_state_max_age 600

  @spec config() :: keyword()
  def config do
    Application.get_env(:drips, __MODULE__, [])
  end

  @spec configured?() :: boolean()
  def configured? do
    cfg = config()
    Enum.all?(@required_keys, &present?(Keyword.get(cfg, &1)))
  end

  @spec app_id() :: String.t() | nil
  def app_id, do: get_string(:app_id)

  @spec app_slug() :: String.t() | nil
  def app_slug, do: get_string(:app_slug)

  @spec client_id() :: String.t() | nil
  def client_id, do: get_string(:client_id)

  @spec client_secret() :: String.t() | nil
  def client_secret, do: get_string(:client_secret)

  @spec private_key() :: String.t() | nil
  def private_key do
    case get_string(:private_key) do
      nil -> nil
      pem -> String.replace(pem, "\\n", "\n")
    end
  end

  @spec webhook_secret() :: String.t() | nil
  def webhook_secret, do: get_string(:webhook_secret)

  @spec req_options() :: keyword()
  def req_options do
    Keyword.get(config(), :req_options, [])
  end

  @doc """
  Signs a time-limited state token binding `user_id` and `organization_id`.
  """
  @spec sign_install_state(%{id: String.t()}, %{id: String.t()}) :: String.t()
  def sign_install_state(%{id: user_id}, %{id: org_id}) do
    Plug.Crypto.sign(
      secret_key_base(),
      @install_state_salt,
      %{user_id: user_id, organization_id: org_id}
    )
  end

  @doc """
  Verifies a signed install state token.
  """
  @spec verify_install_state(String.t() | nil) ::
          {:ok, %{user_id: String.t(), organization_id: String.t()}} | {:error, term()}
  def verify_install_state(state) when is_binary(state) do
    case Plug.Crypto.verify(secret_key_base(), @install_state_salt, state,
           max_age: @install_state_max_age
         ) do
      {:ok, %{user_id: user_id, organization_id: org_id}}
      when is_binary(user_id) and is_binary(org_id) ->
        {:ok, %{user_id: user_id, organization_id: org_id}}

      {:ok, _other} ->
        {:error, :invalid}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def verify_install_state(_state), do: {:error, :missing}

  @doc """
  Builds the GitHub App installation URL with a freshly signed state parameter.
  """
  @spec install_url(%{id: String.t()}, %{id: String.t()}) ::
          {:ok, String.t()} | {:error, :not_configured}
  def install_url(user, organization) do
    if configured?() do
      state = sign_install_state(user, organization)

      url =
        "https://github.com/apps/#{app_slug()}/installations/new?#{URI.encode_query(state: state)}"

      {:ok, url}
    else
      {:error, :not_configured}
    end
  end

  @doc """
  Extracts `ProviderConnection` attributes from a GitHub installation payload.
  """
  @spec extract_installation_attrs(map()) :: {:ok, map()} | {:error, :invalid_installation}
  def extract_installation_attrs(
        %{"id" => id, "account" => %{"id" => account_id, "login" => login} = account} =
          installation
      ) do
    account_type =
      case account["type"] do
        "Organization" -> :organization
        _ -> :user
      end

    status = if installation["suspended_at"], do: :suspended, else: :active

    {:ok,
     %{
       provider: :github,
       external_id: to_string(id),
       external_account_id: to_string(account_id),
       account_name: login,
       account_type: account_type,
       status: status,
       provider_metadata: extract_metadata(installation)
     }}
  end

  def extract_installation_attrs(_), do: {:error, :invalid_installation}

  @doc """
  Extracts optional passive-sync attributes (`account_name`, `provider_metadata`)
  from an `installation` webhook payload, merging into `existing_metadata`.
  """
  @spec extract_passive_sync_attrs(map(), map()) :: map()
  def extract_passive_sync_attrs(installation, existing_metadata \\ %{})
      when is_map(installation) do
    metadata_updates = extract_metadata(installation)
    login = get_in(installation, ["account", "login"])

    %{}
    |> maybe_put(:account_name, if(is_binary(login) and login != "", do: login))
    |> maybe_put(
      :provider_metadata,
      if(map_size(metadata_updates) > 0,
        do: Map.merge(existing_metadata || %{}, metadata_updates)
      )
    )
  end

  defp extract_metadata(installation) do
    %{}
    |> maybe_put("repository_selection", installation["repository_selection"])
    |> maybe_put("html_url", installation["html_url"])
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp secret_key_base do
    DripsWeb.Endpoint.config(:secret_key_base)
  end

  defp get_string(key) do
    case Keyword.get(config(), key) do
      value when is_binary(value) ->
        trimmed = String.trim(value)
        if trimmed == "", do: nil, else: trimmed

      _ ->
        nil
    end
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_), do: false
end
