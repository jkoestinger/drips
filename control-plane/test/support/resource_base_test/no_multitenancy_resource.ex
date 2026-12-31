defmodule Drips.Resource.BaseTest.NoMultitenancyResource do
  @moduledoc false

  use Ash.Resource,
    domain: nil,
    extensions: [Drips.Resource.Base]

  base do
    multitenancy?(false)
  end
end
