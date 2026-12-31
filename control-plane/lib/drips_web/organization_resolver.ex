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
    with {:ok, %Organization{} = org} <-
           Organization
           |> Ash.Query.for_read(:by_slug, %{slug: org_slug})
           |> Ash.read_one(actor: user),
         {:ok, %Membership{} = membership} <-
           Membership
           |> Ash.Query.filter(user_id == ^user.id)
           |> Ash.read_one(tenant: org, actor: user) do
      {:ok, org, membership}
    else
      _ -> :error
    end
  end

  def resolve(_org_slug, _user), do: :error
end
