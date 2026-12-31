defmodule Drips.Organizations.Organization.Validations.ValidSlug do
  @moduledoc """
  Validates organization slug format (2-63 lowercase alphanumeric/hyphen chars,
  no leading/trailing hyphen) and rejects reserved Phoenix Endpoint paths.
  """

  use Ash.Resource.Validation

  @slug_regex ~r/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])$/
  @reserved_slugs ["live", "assets"]

  @impl Ash.Resource.Validation
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.fetch_change(changeset, :slug) do
      {:ok, value} ->
        slug = slug_string(value)

        cond do
          slug in @reserved_slugs ->
            {:error, field: :slug, message: "is reserved and cannot be used"}

          not Regex.match?(@slug_regex, slug) ->
            {:error,
             field: :slug,
             message:
               "must be 2-63 lowercase alphanumeric characters or hyphens and cannot start or end with a hyphen"}

          true ->
            :ok
        end

      :error ->
        :ok
    end
  end

  defp slug_string(%Ash.CiString{string: value}), do: value
  defp slug_string(value) when is_binary(value), do: value
  defp slug_string(_), do: ""
end
