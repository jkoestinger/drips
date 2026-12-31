defmodule Drips.Organizations.Membership.Changes.PreventRemovingLastOwner do
  @moduledoc """
  Prevents demoting or removing the last `:owner` of an organization.
  """

  use Ash.Resource.Change

  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization

  require Ash.Query

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, &check_last_owner/1)
  end

  defp check_last_owner(changeset) do
    if removing_owner?(changeset) do
      lock_organization!(changeset.data.organization_id)
      maybe_reject_last_owner(changeset)
    else
      changeset
    end
  end

  defp maybe_reject_last_owner(changeset) do
    if last_owner?(changeset.data.organization_id) do
      Ash.Changeset.add_error(changeset,
        field: :role,
        message: "cannot remove or demote the last owner of an organization"
      )
    else
      changeset
    end
  end

  defp lock_organization!(organization_id) do
    Organization
    |> Ash.Query.filter(id == ^organization_id)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one!(authorize?: false)
  end

  defp removing_owner?(%{action_type: :destroy, data: %{role: :owner}}), do: true

  defp removing_owner?(%{action_type: :update, data: %{role: :owner}} = changeset) do
    Ash.Changeset.get_attribute(changeset, :role) != :owner
  end

  defp removing_owner?(_changeset), do: false

  defp last_owner?(organization_id) do
    owner_count =
      Membership
      |> Ash.Query.filter(role == :owner)
      |> Ash.count!(tenant: organization_id, authorize?: false)

    owner_count <= 1
  end
end
