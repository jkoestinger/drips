defmodule Drips.Resource.Base do
  @moduledoc """
  Base Spark extension for all Drips Ash resources.

  Adds a `uuid_v7_primary_key :id` attribute and `create_timestamp :inserted_at` /
  `update_timestamp :updated_at` attributes by default. Either can be opted out
  via the `base` DSL section.
  """

  @base %Spark.Dsl.Section{
    name: :base,
    describe: "Configure default base attributes added by `Drips.Resource.Base`.",
    schema: [
      primary_key?: [
        type: :boolean,
        default: true,
        doc: "Whether to add a `uuid_v7_primary_key :id` attribute."
      ],
      timestamps?: [
        type: :boolean,
        default: true,
        doc:
          "Whether to add `create_timestamp :inserted_at` and `update_timestamp :updated_at` attributes."
      ]
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@base],
    transformers: [Drips.Resource.Base.Transformers.AddBaseAttributes]
end
