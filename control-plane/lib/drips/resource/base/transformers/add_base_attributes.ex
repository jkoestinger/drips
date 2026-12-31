defmodule Drips.Resource.Base.Transformers.AddBaseAttributes do
  @moduledoc """
  Adds default `:id` UUIDv7 primary key and `:inserted_at` / `:updated_at`
  timestamps to resources using `Drips.Resource.Base`.
  """

  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def before?(_), do: true

  @impl Spark.Dsl.Transformer
  def transform(dsl_state) do
    primary_key? = Transformer.get_option(dsl_state, [:base], :primary_key?, true)
    timestamps? = Transformer.get_option(dsl_state, [:base], :timestamps?, true)

    with {:ok, dsl_state} <- maybe_add_primary_key(dsl_state, primary_key?) do
      maybe_add_timestamps(dsl_state, timestamps?)
    end
  end

  defp maybe_add_primary_key(dsl_state, false), do: {:ok, dsl_state}

  defp maybe_add_primary_key(dsl_state, true) do
    if has_attribute?(dsl_state, :id) do
      {:ok, dsl_state}
    else
      with {:ok, attr} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :uuid_v7_primary_key,
               name: :id
             ) do
        {:ok, Transformer.add_entity(dsl_state, [:attributes], attr, type: :prepend)}
      end
    end
  end

  defp maybe_add_timestamps(dsl_state, false), do: {:ok, dsl_state}

  defp maybe_add_timestamps(dsl_state, true) do
    with {:ok, dsl_state} <- maybe_add_attribute(dsl_state, :inserted_at, :create_timestamp) do
      maybe_add_attribute(dsl_state, :updated_at, :update_timestamp)
    end
  end

  defp maybe_add_attribute(dsl_state, name, entity_name) do
    if has_attribute?(dsl_state, name) do
      {:ok, dsl_state}
    else
      with {:ok, attr} <-
             Transformer.build_entity(Ash.Resource.Dsl, [:attributes], entity_name, name: name) do
        {:ok, Transformer.add_entity(dsl_state, [:attributes], attr, type: :append)}
      end
    end
  end

  defp has_attribute?(dsl_state, name) do
    dsl_state
    |> Transformer.get_entities([:attributes])
    |> Enum.any?(&(&1.name == name))
  end
end
