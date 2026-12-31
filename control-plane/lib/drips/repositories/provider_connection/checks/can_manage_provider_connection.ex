defmodule Drips.Repositories.ProviderConnection.Checks.CanManageProviderConnection do
  @moduledoc """
  Policy check authorizing `:owner` or `:admin` members to create a `ProviderConnection`
  within the target `Organization`.
  """

  use Ash.Policy.SimpleCheck

  alias Drips.Accounts.User
  alias Drips.Organizations.Membership

  require Ash.Query

  @impl Ash.Policy.Check
  def describe(_opts), do: "actor is an owner or admin in the target organization"

  @impl Ash.Policy.SimpleCheck
  def match?(%User{id: actor_id}, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    org_id = changeset.tenant || Ash.Changeset.get_attribute(changeset, :organization_id)

    if is_nil(org_id) do
      false
    else
      Membership
      |> Ash.Query.filter(user_id == ^actor_id and role in [:owner, :admin])
      |> Ash.exists?(tenant: org_id, authorize?: false)
    end
  end

  def match?(_actor, _context, _opts), do: false
end
