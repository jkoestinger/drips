defmodule Drips.Repositories.ConnectionStatus do
  @moduledoc """
  Lifecycle status of a provider connection.
  """

  use Ash.Type.Enum, values: [:active, :suspended]
end
