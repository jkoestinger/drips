defmodule Drips.Organizations.Membership.Checks.CanCreateMembership do
  @moduledoc """
  Policy check authorizing membership creation based on the actor's role in the target organization.

  - `:owner` can create memberships with any role.
  - `:admin` can create `:member` memberships only.
  """

  use Ash.Policy.SimpleCheck

  alias Drips.Accounts.User
  alias Drips.Organizations.Membership

  require Ash.Query

  @impl Ash.Policy.Check
  def describe(_opts), do: "actor has permission to create a membership with this role"

  @impl Ash.Policy.SimpleCheck
  def match?(%User{id: actor_id}, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    org_id = changeset.tenant || Ash.Changeset.get_attribute(changeset, :organization_id)
    target_role = Ash.Changeset.get_attribute(changeset, :role)

    if is_nil(org_id) do
      false
    else
      case fetch_actor_role(actor_id, org_id) do
        :owner -> true
        :admin -> target_role == :member
        _ -> false
      end
    end
  end

  def match?(_actor, _context, _opts), do: false

  defp fetch_actor_role(actor_id, org_id) do
    Membership
    |> Ash.Query.filter(user_id == ^actor_id)
    |> Ash.read_one!(tenant: org_id, authorize?: false)
    |> case do
      %Membership{role: role} -> role
      nil -> nil
    end
  end
end
