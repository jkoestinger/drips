defmodule Drips.Repositories.Provider do
  @moduledoc """
  External repository platform provider.
  """

  use Ash.Type.Enum, values: [:github]
end
