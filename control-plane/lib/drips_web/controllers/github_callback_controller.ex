defmodule DripsWeb.GitHubCallbackController do
  @moduledoc """
  Handles the GitHub App installation and setup OAuth callback at
  `GET /-/providers/github/callback`.
  """

  use DripsWeb, :controller

  alias Drips.Accounts.User
  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization
  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.Client
  alias Drips.Repositories.ProviderConnection

  require Ash.Query

  @invalid_state_message "Invalid or expired GitHub connection request. Please start the connection from your organization's Connections settings."
  @cross_org_conflict_message "This GitHub installation is already connected to another organization."
  @unique_constraint_name "provider_connections_unique_provider_external_id_index"

  def callback(%{assigns: %{current_user: %User{} = user}} = conn, params) do
    with {:ok, %{user_id: state_user_id, organization_id: org_id}} <-
           GitHub.verify_install_state(params["state"]),
         true <- state_user_id == user.id,
         {:ok, %Organization{} = org} <- authorize_org_manager(user, org_id) do
      handle_authorized_callback(conn, user, org, params)
    else
      _ ->
        conn
        |> put_flash(:error, @invalid_state_message)
        |> redirect(to: ~p"/")
    end
  end

  def callback(conn, _params) do
    redirect(conn, to: ~p"/-/sign-in")
  end

  defp handle_authorized_callback(conn, _user, org, %{"setup_action" => "request"}) do
    conn
    |> put_flash(
      :info,
      "Installation request submitted. A GitHub organization owner must approve the request before the connection becomes active."
    )
    |> redirect(to: connections_path(org))
  end

  defp handle_authorized_callback(
         conn,
         user,
         org,
         %{"installation_id" => installation_id, "code" => code}
       )
       when is_binary(installation_id) and installation_id != "" and is_binary(code) and
              code != "" do
    with :ok <- Client.verify_user_installation(code, installation_id),
         {:ok, installation} <- Client.get_installation(installation_id),
         {:ok, attrs} <- GitHub.extract_installation_attrs(installation),
         {:ok, connection} <- upsert_connection(org, user, attrs) do
      conn
      |> put_flash(:info, "Connected GitHub account #{connection.account_name}.")
      |> redirect(to: connections_path(org))
    else
      {:error, :already_connected_elsewhere} ->
        conn
        |> put_flash(:error, @cross_org_conflict_message)
        |> redirect(to: connections_path(org))

      {:error, :installation_not_accessible} ->
        conn
        |> put_flash(
          :error,
          "Could not verify your access to this GitHub installation. Please try again."
        )
        |> redirect(to: connections_path(org))

      {:error, _reason} ->
        conn
        |> put_flash(:error, "Could not complete GitHub connection. Please try again.")
        |> redirect(to: connections_path(org))
    end
  end

  defp handle_authorized_callback(conn, _user, org, _params) do
    conn
    |> put_flash(:error, "Missing GitHub installation details. Please try again.")
    |> redirect(to: connections_path(org))
  end

  defp authorize_org_manager(%User{id: user_id} = user, org_id) do
    with {:ok, %Membership{role: role}} when role in [:owner, :admin] <-
           Membership
           |> Ash.Query.filter(user_id == ^user_id)
           |> Ash.read_one(tenant: org_id, authorize?: false),
         {:ok, %Organization{} = org} <-
           Organization
           |> Ash.Query.filter(id == ^org_id)
           |> Ash.read_one(actor: user) do
      {:ok, org}
    else
      _ -> :error
    end
  end

  defp upsert_connection(org, user, attrs) do
    create_connection(org, user, attrs)
  end

  defp update_existing_connection(existing, org, user, attrs) do
    existing
    |> Ash.Changeset.for_update(
      :update,
      %{
        external_account_id: attrs.external_account_id,
        account_name: attrs.account_name,
        account_type: attrs.account_type,
        provider_metadata: attrs.provider_metadata,
        status: attrs.status
      },
      tenant: org,
      actor: user
    )
    |> Ash.update()
  end

  defp create_connection(org, user, attrs) do
    ProviderConnection
    |> Ash.Changeset.for_create(
      :create,
      Map.put(attrs, :installed_at, DateTime.utc_now()),
      tenant: org,
      actor: user
    )
    |> Ash.create()
    |> case do
      {:ok, connection} ->
        {:ok, connection}

      {:error, %Ash.Error.Invalid{} = error} ->
        handle_create_invalid(error, org, user, attrs)

      {:error, error} ->
        {:error, error}
    end
  end

  defp handle_create_invalid(error, org, user, attrs) do
    if unique_conflict?(error) do
      resolve_unique_conflict(org, user, attrs)
    else
      {:error, error}
    end
  end

  defp resolve_unique_conflict(org, user, attrs) do
    case find_global_connection(attrs.external_id) do
      {:ok, %ProviderConnection{organization_id: org_id} = existing} when org_id == org.id ->
        update_existing_connection(existing, org, user, attrs)

      {:ok, %ProviderConnection{}} ->
        {:error, :already_connected_elsewhere}

      _ ->
        {:error, :already_connected_elsewhere}
    end
  end

  defp find_global_connection(external_id) do
    ProviderConnection
    |> Ash.Query.for_read(:by_provider_and_external_id, %{
      provider: :github,
      external_id: external_id
    })
    |> Ash.read_one(authorize?: false)
  end

  defp unique_conflict?(%Ash.Error.Invalid{errors: errors}) do
    Enum.any?(errors, fn
      %Ash.Error.Changes.InvalidAttribute{
        private_vars: [constraint: @unique_constraint_name]
      } ->
        true

      %Ash.Error.Changes.InvalidAttribute{field: field, message: "has already been taken"}
      when field in [:provider, :external_id] ->
        true

      %Ash.Error.Changes.InvalidAttribute{private_vars: vars} when is_list(vars) ->
        Keyword.get(vars, :constraint) == @unique_constraint_name

      _ ->
        false
    end)
  end

  defp connections_path(org) do
    ~p"/#{Ash.CiString.value(org.slug)}/settings/connections"
  end
end
