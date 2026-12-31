defmodule Drips.Resource.BaseTest.NoTimestampsResource do
  @moduledoc false

  use Ash.Resource,
    domain: nil,
    extensions: [Drips.Resource.Base]

  base do
    timestamps?(false)
  end
end
