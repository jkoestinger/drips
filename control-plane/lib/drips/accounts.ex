defmodule Drips.Accounts do
  @moduledoc """
  Accounts domain managing users and authentication tokens.
  """

  use Ash.Domain, otp_app: :drips, extensions: [AshAdmin.Domain]

  admin do
    show? true
  end

  resources do
    resource Drips.Accounts.Token
    resource Drips.Accounts.User
  end
end
