defmodule DripsWeb.ConnectionsLive do
  @moduledoc """
  Organization settings LiveView for managing `Drips.Repositories.ProviderConnection`s
  at `/:org_slug/settings/connections`.
  """

  use DripsWeb, :live_view

  alias Drips.Repositories.GitHub
  alias Drips.Repositories.ProviderConnection

  require Ash.Query

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    org = socket.assigns.current_organization
    user = socket.assigns.current_user
    membership = socket.assigns.current_membership

    connections =
      ProviderConnection
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.read!(tenant: org, actor: user)

    socket =
      socket
      |> assign(:page_title, "Connections — #{org.name}")
      |> assign(:can_manage, membership.role in [:owner, :admin])
      |> assign(:github_configured?, GitHub.configured?())
      |> stream(:connections, connections)

    {:ok, socket}
  end

  @impl Phoenix.LiveView
  def handle_event("connect_github", _params, socket) do
    if socket.assigns.can_manage do
      case GitHub.install_url(socket.assigns.current_user, socket.assigns.current_organization) do
        {:ok, url} ->
          {:noreply, redirect(socket, external: url)}

        {:error, :not_configured} ->
          {:noreply, put_flash(socket, :error, "GitHub App is not configured.")}
      end
    else
      {:noreply, put_flash(socket, :error, "You do not have permission to manage connections.")}
    end
  end

  def handle_event("disconnect", %{"id" => connection_id}, socket) do
    if socket.assigns.can_manage do
      disconnect_connection(socket, connection_id)
    else
      {:noreply, put_flash(socket, :error, "You do not have permission to manage connections.")}
    end
  end

  defp disconnect_connection(socket, connection_id) do
    org = socket.assigns.current_organization
    user = socket.assigns.current_user

    with {:ok, %ProviderConnection{} = connection} <- fetch_connection(connection_id, org, user),
         :ok <- Ash.destroy(connection, action: :disconnect, tenant: org, actor: user) do
      {:noreply,
       socket
       |> stream_delete(:connections, connection)
       |> put_flash(:info, "Disconnected #{connection.account_name}.")}
    else
      {:ok, nil} ->
        {:noreply, put_flash(socket, :error, "Connection not found.")}

      {:error, _error} ->
        {:noreply,
         put_flash(socket, :error, "Could not disconnect connection. Please try again.")}
    end
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="space-y-6">
        <div class="flex items-center justify-between gap-4">
          <div>
            <h1 class="text-2xl font-semibold tracking-tight">Connections</h1>
            <p class="mt-1 text-sm opacity-75">
              External repository platform connections for {@current_organization.name}.
            </p>
          </div>

          <button
            :if={@can_manage}
            id="connect-github-button"
            type="button"
            phx-click="connect_github"
            disabled={not @github_configured?}
            class="btn btn-primary"
          >
            <.icon name="hero-link" class="size-4" /> Connect GitHub
          </button>
        </div>

        <div
          :if={not @github_configured?}
          id="github-unconfigured-notice"
          role="alert"
          class="alert alert-warning"
        >
          <.icon name="hero-exclamation-triangle" class="size-5" />
          <span>
            GitHub App is not configured for this Drips instance. Set the GitHub App environment variables to enable connecting GitHub accounts.
          </span>
        </div>

        <div id="connections-list" phx-update="stream" class="space-y-3">
          <div
            id="connections-empty"
            class="hidden only:block rounded-box border border-base-300 p-8 text-center"
          >
            <p class="text-sm opacity-75">No provider connections configured yet.</p>
          </div>

          <div
            :for={{dom_id, connection} <- @streams.connections}
            id={dom_id}
            class="card border border-base-300 bg-base-100"
          >
            <div class="card-body flex-row items-center justify-between gap-4 p-4">
              <div class="space-y-1">
                <div class="flex flex-wrap items-center gap-2">
                  <span class="badge badge-neutral">{provider_label(connection.provider)}</span>
                  <span class="font-medium">{connection.account_name}</span>
                  <span class="badge badge-ghost badge-sm">
                    {account_type_label(connection.account_type)}
                  </span>
                  <span class={[
                    "badge badge-sm",
                    if(connection.status == :active, do: "badge-success", else: "badge-warning")
                  ]}>
                    {status_label(connection.status)}
                  </span>
                </div>

                <p class="text-xs opacity-70">
                  Connected {format_timestamp(connection.installed_at)}
                </p>
              </div>

              <div :if={@can_manage} class="flex items-center gap-2">
                <a
                  :if={configure_url = safe_https_url(connection.provider_metadata["html_url"])}
                  id={"connection-configure-#{connection.id}"}
                  href={configure_url}
                  target="_blank"
                  rel="noopener noreferrer"
                  class="btn btn-ghost btn-sm"
                >
                  Configure on GitHub <.icon name="hero-arrow-top-right-on-square" class="size-4" />
                </a>

                <button
                  id={"connection-disconnect-#{connection.id}"}
                  type="button"
                  phx-click="disconnect"
                  phx-value-id={connection.id}
                  data-confirm={"Disconnect #{connection.account_name}? This will also uninstall the GitHub App installation."}
                  class="btn btn-error btn-outline btn-sm"
                >
                  Disconnect
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp fetch_connection(id, org, user) do
    ProviderConnection
    |> Ash.Query.filter(id == ^id)
    |> Ash.read_one(tenant: org, actor: user)
  end

  defp provider_label(:github), do: "GitHub"

  defp account_type_label(:organization), do: "Organization"
  defp account_type_label(:user), do: "User"

  defp status_label(:active), do: "Active"
  defp status_label(:suspended), do: "Suspended"

  defp format_timestamp(%DateTime{} = dt) do
    Calendar.strftime(dt, "%Y-%m-%d %H:%M UTC")
  end

  defp safe_https_url(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: "https", host: host} when is_binary(host) and host != "" -> url
      _ -> nil
    end
  end

  defp safe_https_url(_), do: nil
end
