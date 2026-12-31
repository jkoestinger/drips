defmodule Drips.Resource.Base do
  @moduledoc """
  Base Spark extension for all Drips Ash resources.

  Adds a `uuid_v7_primary_key :id` attribute, `create_timestamp :inserted_at` /
  `update_timestamp :updated_at` attributes, and attribute-based multitenancy
  keyed on `:organization_id` by default. Any of these defaults can be configured
  or opted out via the `base` DSL section.
  """

  @base %Spark.Dsl.Section{
    name: :base,
    describe:
      "Configure default base attributes and multitenancy added by `Drips.Resource.Base`.",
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
      ],
      multitenancy?: [
        type: :boolean,
        default: true,
        doc:
          "Whether to add `belongs_to :organization` and attribute-based multitenancy on `:organization_id`."
      ],
      global?: [
        type: :boolean,
        default: false,
        doc:
          "Whether the resource may be queried globally without setting a tenant when `multitenancy?` is `true`."
      ]
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@base],
    transformers: [
      Drips.Resource.Base.Transformers.AddBaseAttributes,
      Drips.Resource.Base.Transformers.AddMultitenancy
    ]
end
