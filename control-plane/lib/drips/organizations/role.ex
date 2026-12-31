defmodule Drips.Organizations.Role do
  @moduledoc """
  Permission level a user holds within an organization.
  """

  use Ash.Type.Enum, values: [:owner, :admin, :member]
end
