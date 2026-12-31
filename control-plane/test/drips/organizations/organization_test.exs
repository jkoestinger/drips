defmodule Drips.Organizations.OrganizationTest do
  use Drips.DataCase, async: true

  alias Ash.Resource.Info
  alias Drips.AccountsFixtures
  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization
  alias Drips.OrganizationsFixtures

  describe "multitenancy configuration and Ash.ToTenant" do
    test "opts out of multitenancy and implements Ash.ToTenant returning id" do
      # Given
      user = Ash.Generator.generate(AccountsFixtures.user())

      # When
      org =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Acme Corp", slug: "acme-corp"}, actor: user)
        |> Ash.create!()

      # Then
      assert is_nil(Info.multitenancy_strategy(Organization))
      assert Ash.ToTenant.to_tenant(org, Membership) == org.id
    end
  end

  describe "create" do
    test "automatically creates an :owner membership for the creating actor" do
      # Given
      user = Ash.Generator.generate(AccountsFixtures.user())

      # When
      org =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Acme", slug: "acme"}, actor: user)
        |> Ash.create!()

      # Then
      memberships = Ash.read!(Membership, tenant: org, actor: user)
      assert [%{user_id: user_id, organization_id: org_id, role: :owner}] = memberships
      assert user_id == user.id
      assert org_id == org.id
    end

    test "forbids unauthenticated and non-User creation" do
      # When
      nil_actor_result =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Acme", slug: "acme"}, actor: nil)
        |> Ash.create()

      non_user_result =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Acme", slug: "acme-non-user"},
          actor: %{id: Ash.UUIDv7.generate()}
        )
        |> Ash.create()

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = nil_actor_result
      assert {:error, %Ash.Error.Forbidden{}} = non_user_result
    end
  end

  describe "slug normalization, validation, and uniqueness" do
    test "trims and downcases slug on create and update" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())

      # When
      org =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Acme", slug: "  My-Org  "}, actor: owner)
        |> Ash.create!()

      updated =
        org
        |> Ash.Changeset.for_update(:update, %{slug: "  Renamed-Org  "}, actor: owner)
        |> Ash.update!()

      # Then
      assert Ash.CiString.value(org.slug) == "my-org"
      assert Ash.CiString.value(updated.slug) == "renamed-org"
    end

    test "accepts 2-char and 63-char valid slugs" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      long_slug = String.duplicate("a", 63)

      # When
      short_org =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Short", slug: "ab"}, actor: owner)
        |> Ash.create!()

      long_org =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Long", slug: long_slug}, actor: owner)
        |> Ash.create!()

      # Then
      assert Ash.CiString.value(short_org.slug) == "ab"
      assert Ash.CiString.value(long_org.slug) == long_slug
    end

    test "rejects invalid slug formats" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      too_long = String.duplicate("a", 64)
      invalid_slugs = ["a", "-", "-abc", "abc-", "foo_bar", "foo bar", too_long]

      # When
      results =
        Enum.map(invalid_slugs, fn slug ->
          Organization
          |> Ash.Changeset.for_create(:create, %{name: "Bad", slug: slug}, actor: owner)
          |> Ash.create()
        end)

      # Then
      assert Enum.all?(results, &match?({:error, %Ash.Error.Invalid{}}, &1))
    end

    test "rejects reserved endpoint and static slugs case-insensitively" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())

      # When
      results =
        Enum.map(["live", "assets", "fonts", "images", "LIVE", " Assets ", "FONTS"], fn slug ->
          Organization
          |> Ash.Changeset.for_create(:create, %{name: "Reserved", slug: slug}, actor: owner)
          |> Ash.create()
        end)

      # Then
      assert Enum.all?(results, &match?({:error, %Ash.Error.Invalid{}}, &1))
    end

    test "enforces case-insensitive uniqueness on slug" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())

      _existing =
        Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))

      # When
      result =
        Organization
        |> Ash.Changeset.for_create(:create, %{name: "Other", slug: "ACME"}, actor: owner)
        |> Ash.create()

      # Then
      assert {:error, %Ash.Error.Invalid{}} = result
    end
  end

  describe "policies" do
    defp create_org_with_roles do
      owner = Ash.Generator.generate(AccountsFixtures.user())
      admin = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _admin_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: admin.id, role: :admin)
        )

      _member_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      %{owner: owner, admin: admin, member: member, org: org}
    end

    test "read returns only organizations where the user has a membership" do
      # Given
      %{owner: owner, member: member, org: org} = create_org_with_roles()
      outsider = Ash.Generator.generate(AccountsFixtures.user())

      # When
      owner_orgs = Ash.read!(Organization, actor: owner)
      member_orgs = Ash.read!(Organization, actor: member)
      outsider_orgs = Ash.read!(Organization, actor: outsider)

      # Then
      assert Enum.map(owner_orgs, & &1.id) == [org.id]
      assert Enum.map(member_orgs, & &1.id) == [org.id]
      assert outsider_orgs == []
    end

    test "update is allowed only for :owner" do
      # Given
      %{owner: owner, admin: admin, member: member, org: org} = create_org_with_roles()

      # When
      admin_result =
        org
        |> Ash.Changeset.for_update(:update, %{name: "Admin Edit"}, actor: admin)
        |> Ash.update()

      member_result =
        org
        |> Ash.Changeset.for_update(:update, %{name: "Member Edit"}, actor: member)
        |> Ash.update()

      owner_result =
        org
        |> Ash.Changeset.for_update(:update, %{name: "Owner Edit", slug: "new-slug"},
          actor: owner
        )
        |> Ash.update()

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = admin_result
      assert {:error, %Ash.Error.Forbidden{}} = member_result
      assert {:ok, %{name: "Owner Edit"} = updated} = owner_result
      assert Ash.CiString.value(updated.slug) == "new-slug"
    end

    test "destroy is allowed only for :owner" do
      # Given
      %{owner: owner, admin: admin, member: member, org: org} = create_org_with_roles()

      # When
      admin_result = Ash.destroy(org, actor: admin)
      member_result = Ash.destroy(org, actor: member)
      owner_result = Ash.destroy(org, actor: owner)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = admin_result
      assert {:error, %Ash.Error.Forbidden{}} = member_result
      assert :ok = owner_result
      assert Ash.read!(Organization, actor: owner) == []
    end

    test "owner of one organization cannot update or destroy another organization" do
      # Given
      owner_a = Ash.Generator.generate(AccountsFixtures.user())
      owner_b = Ash.Generator.generate(AccountsFixtures.user())
      _org_a = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_a))
      org_b = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_b))

      # When
      update_result =
        org_b
        |> Ash.Changeset.for_update(:update, %{name: "Hijacked"}, actor: owner_a)
        |> Ash.update()

      destroy_result = Ash.destroy(org_b, actor: owner_a)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = update_result
      assert {:error, %Ash.Error.Forbidden{}} = destroy_result
    end
  end
end
