defmodule Drips.Resource.BaseTest.OptOutAllResource do
  @moduledoc false

  use Ash.Resource,
    domain: nil,
    extensions: [Drips.Resource.Base]

  base do
    primary_key? false
    timestamps?(false)
    multitenancy?(false)
  end

  attributes do
    attribute :code, :string, primary_key?: true, allow_nil?: false
  end
end
