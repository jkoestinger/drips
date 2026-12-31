defmodule Drips.Resource.BaseTest.GlobalMultitenancyResource do
  @moduledoc false

  use Ash.Resource,
    domain: nil,
    extensions: [Drips.Resource.Base]

  base do
    global? true
  end
end
