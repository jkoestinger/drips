defmodule Drips.Resource.Base.Transformers.AddMultitenancy do
  @moduledoc """
  Adds `belongs_to :organization` and attribute-based multitenancy keyed on
  `:organization_id` to resources using `Drips.Resource.Base`.
  """

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def before?(_), do: true

  @impl Spark.Dsl.Transformer
  def transform(dsl_state) do
    multitenancy? = Transformer.get_option(dsl_state, [:base], :multitenancy?, true)
    global? = Transformer.get_option(dsl_state, [:base], :global?, false)

    maybe_add_multitenancy(dsl_state, multitenancy?, global?)
  end

  defp maybe_add_multitenancy(dsl_state, false, _global?), do: {:ok, dsl_state}

  defp maybe_add_multitenancy(dsl_state, true, global?) do
    with {:ok, dsl_state} <- maybe_add_organization_relationship(dsl_state) do
      dsl_state =
        dsl_state
        |> Transformer.set_option([:multitenancy], :strategy, :attribute)
        |> Transformer.set_option([:multitenancy], :attribute, :organization_id)
        |> Transformer.set_option([:multitenancy], :global?, global?)

      {:ok, dsl_state}
    end
  end

  defp maybe_add_organization_relationship(dsl_state) do
    if has_relationship?(dsl_state, :organization) do
      {:ok, dsl_state}
    else
      with {:ok, rel} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:relationships], :belongs_to,
               name: :organization,
               destination: Drips.Organizations.Organization,
               allow_nil?: false,
               public?: false,
               attribute_type: :uuid_v7
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:relationships], rel, type: :append)}
      end
    end
  end

  defp has_relationship?(dsl_state, name) do
    dsl_state
    |> Transformer.get_entities([:relationships])
    |> Enum.any?(&(&1.name == name))
  end
end
