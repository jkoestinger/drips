defmodule Drips.Organizations.Organization.Changes.NormalizeSlug do
  @moduledoc """
  Trims and downcases the organization `:slug` attribute on create and update.
  """

  use Ash.Resource.Change

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    case Ash.Changeset.fetch_change(changeset, :slug) do
      {:ok, value} when not is_nil(value) ->
        normalized = value |> to_string() |> String.trim() |> String.downcase()
        Ash.Changeset.force_change_attribute(changeset, :slug, Ash.CiString.new(normalized))

      _ ->
        changeset
    end
  end
end
