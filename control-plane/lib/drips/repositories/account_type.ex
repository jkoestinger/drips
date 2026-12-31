defmodule Drips.Repositories.AccountType do
  @moduledoc """
  External account type on the repository provider platform.
  """

  use Ash.Type.Enum, values: [:organization, :user]
end
