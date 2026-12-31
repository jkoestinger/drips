defmodule Drips.Resource.BaseTest.DefaultResource do
  @moduledoc false

  use Ash.Resource,
    domain: nil,
    extensions: [Drips.Resource.Base]

  attributes do
    attribute :name, :string
  end
end
