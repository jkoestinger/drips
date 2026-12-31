defmodule Drips.AccountsFixtures do
  @moduledoc false

  use Ash.Generator

  def user(opts \\ []) do
    changeset_generator(
      Drips.Accounts.User,
      :register_with_password,
      defaults: [
        email: sequence(:email, &"user#{&1}@example.com"),
        password: "password123",
        password_confirmation: "password123"
      ],
      overrides: opts,
      authorize?: false
    )
  end
end
