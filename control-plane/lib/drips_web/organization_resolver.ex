defmodule DripsWeb.OrganizationResolver do
  @moduledoc """
  Resolves an `:org_slug` and authenticated user to an `Organization` and `Membership`.
  """

  alias Drips.Accounts.User
  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization

  require Ash.Query

  @spec resolve(String.t() | nil, User.t()) :: {:ok, Organization.t(), Membership.t()} | :error
  def resolve(org_slug, %User{} = user) when is_binary(org_slug) do
    with {:ok, %Organization{} = org} <- fetch_organization(org_slug, user),
         {:ok, %Membership{} = membership} <- fetch_membership(org, user) do
      {:ok, org, membership}
    end
  end

  def resolve(_org_slug, _user), do: :error

  defp fetch_organization(org_slug, user) do
    Organization
    |> Ash.Query.for_read(:by_slug, %{slug: org_slug})
    |> Ash.read_one(actor: user)
    |> handle_read_result()
  end

  defp fetch_membership(org, user) do
    Membership
    |> Ash.Query.filter(user_id == ^user.id)
    |> Ash.read_one(tenant: org, actor: user)
    |> handle_read_result()
  end

  defp handle_read_result({:ok, nil}), do: :error
  defp handle_read_result({:ok, record}), do: {:ok, record}
  defp handle_read_result({:error, %Ash.Error.Invalid{}}), do: :error
  defp handle_read_result({:error, error}), do: raise(error)
end
