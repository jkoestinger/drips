defmodule Drips.Secrets do
  @moduledoc """
  Provides application secrets for AshAuthentication.
  """

  use AshAuthentication.Secret

  def secret_for(
        [:authentication, :tokens, :signing_secret],
        Drips.Accounts.User,
        _opts,
        _context
      ) do
    Application.fetch_env(:drips, :token_signing_secret)
  end
end
