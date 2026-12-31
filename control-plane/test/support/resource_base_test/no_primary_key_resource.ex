defmodule Drips.Resource.BaseTest.NoPrimaryKeyResource do
  @moduledoc false

  use Ash.Resource,
    domain: nil,
    extensions: [Drips.Resource.Base]

  base do
    primary_key? false
  end

  attributes do
    attribute :code, :string, primary_key?: true, allow_nil?: false
  end
end
