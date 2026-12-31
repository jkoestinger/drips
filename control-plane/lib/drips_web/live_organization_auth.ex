defmodule DripsWeb.LiveOrganizationAuth do
  @moduledoc """
  LiveView `on_mount` hook for `/:org_slug/...` routes.

  Checks authentication first (redirecting to `/-/sign-in` without checking
  `:org_slug`), then resolves `:org_slug` to `:current_organization` and
  `:current_membership`, raising `DripsWeb.NotFoundError` (HTTP 404) for
  unknown slugs or non-member organizations.
  """

  import Phoenix.Component

  use DripsWeb, :verified_routes

  alias Drips.Accounts.User
  alias DripsWeb.NotFoundError
  alias DripsWeb.OrganizationResolver

  def on_mount(:require_organization, params, _session, socket) do
    case socket.assigns[:current_user] do
      %User{} = user ->
        case OrganizationResolver.resolve(params["org_slug"], user) do
          {:ok, org, membership} ->
            {:cont,
             socket
             |> assign(:current_organization, org)
             |> assign(:current_membership, membership)}

          :error ->
            raise NotFoundError
        end

      _ ->
        {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/-/sign-in")}
    end
  end
end
