defmodule Drips.Organizations do
  @moduledoc """
  Organizations domain managing organizations and user memberships.
  """

  use Ash.Domain, otp_app: :drips, extensions: [AshAdmin.Domain]

  admin do
    show? true
  end

  resources do
    resource Drips.Organizations.Organization
    resource Drips.Organizations.Membership
  end
end
