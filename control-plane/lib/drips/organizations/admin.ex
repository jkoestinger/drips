defmodule Drips.Organizations.Admin do
  @moduledoc """
  AshAdmin tenant typeahead callback for selecting organizations.
  """

  alias Drips.Organizations.Organization

  require Ash.Query

  @max_results 25

  @doc """
  Searches organizations by name or slug for AshAdmin's typeahead tenant selector.

  Intentionally arity-1 only (no default argument) so `AshAdmin.tenant_mode/0`
  selects `:typeahead` rather than `:dropdown`.
  """
  @spec search_tenants(String.t() | nil) :: [%{label: String.t(), value: String.t()}]
  def search_tenants(search) do
    term = search |> to_string() |> String.trim()

    Organization
    |> maybe_filter_search(term)
    |> Ash.Query.sort(name: :asc)
    |> Ash.Query.limit(@max_results)
    |> Ash.read!(authorize?: false)
    |> Enum.map(fn org ->
      %{label: "#{org.name} (#{org.slug})", value: org.id}
    end)
  end

  defp maybe_filter_search(query, ""), do: query

  defp maybe_filter_search(query, term) do
    ci_term = Ash.CiString.new(term)

    case Ecto.UUID.cast(term) do
      {:ok, uuid} ->
        Ash.Query.filter(
          query,
          id == ^uuid or contains(name, ^ci_term) or contains(slug, ^ci_term)
        )

      :error ->
        Ash.Query.filter(query, contains(name, ^ci_term) or contains(slug, ^ci_term))
    end
  end
end
