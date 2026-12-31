defmodule Drips.AccountsTest do
  use Drips.DataCase, async: true

  alias Ash.Resource.Info
  alias Drips.Accounts.Token
  alias Drips.Accounts.User
  alias Drips.AccountsFixtures
  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization

  describe "global opt-out" do
    test "User and Token remain non-multitenant" do
      # When
      user_strategy = Info.multitenancy_strategy(User)
      token_strategy = Info.multitenancy_strategy(Token)

      # Then
      assert is_nil(user_strategy)
      assert is_nil(Info.relationship(User, :organization))
      assert is_nil(Info.attribute(User, :organization_id))

      assert is_nil(token_strategy)
      assert is_nil(Info.relationship(Token, :organization))
      assert is_nil(Info.attribute(Token, :organization_id))
    end

    test "user registration starts users with zero organizations and memberships" do
      # When
      user = Ash.Generator.generate(AccountsFixtures.user())

      # Then
      assert Ash.read!(Organization, actor: user) == []
      assert Ash.read!(Membership, actor: user) == []
    end
  end
end
