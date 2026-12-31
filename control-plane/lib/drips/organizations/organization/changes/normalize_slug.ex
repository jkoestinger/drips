defmodule Drips.Organizations.Organization.Changes.NormalizeSlug do
  @moduledoc """
  Trims and downcases the organization `:slug` attribute on create and update.
  """

  use Ash.Resource.Change

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    case Ash.Changeset.fetch_change(changeset, :slug) do
      {:ok, %Ash.CiString{string: value}} ->
        normalize(changeset, value)

      {:ok, value} when is_binary(value) ->
        normalize(changeset, value)

      _ ->
        changeset
    end
  end

  defp normalize(changeset, value) do
    normalized = value |> String.trim() |> String.downcase()
    Ash.Changeset.force_change_attribute(changeset, :slug, Ash.CiString.new(normalized))
  end
end
