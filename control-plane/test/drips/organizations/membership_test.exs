defmodule Drips.Organizations.MembershipTest do
  use Drips.DataCase, async: true

  alias Ash.Resource.Info
  alias Drips.AccountsFixtures
  alias Drips.Organizations.Membership
  alias Drips.OrganizationsFixtures

  describe "multitenancy and identity" do
    test "uses attribute-based multitenancy with global? true" do
      # When
      strategy = Info.multitenancy_strategy(Membership)
      attribute = Info.multitenancy_attribute(Membership)
      global? = Info.multitenancy_global?(Membership)

      # Then
      assert strategy == :attribute
      assert attribute == :organization_id
      assert global? == true
    end

    test "enforces unique membership per organization and user" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _existing =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      # When
      result =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: member.id, role: :admin},
          tenant: org,
          actor: owner
        )
        |> Ash.create()

      # Then
      assert {:error, %Ash.Error.Invalid{}} = result
    end
  end

  describe "read policies" do
    test "users can read their own memberships globally across organizations" do
      # Given
      alice = Ash.Generator.generate(AccountsFixtures.user())
      bob = Ash.Generator.generate(AccountsFixtures.user())
      org_a = Ash.Generator.generate(OrganizationsFixtures.organization(actor: alice))
      org_b = Ash.Generator.generate(OrganizationsFixtures.organization(actor: bob))

      _alice_in_b =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org_b, user_id: alice.id, role: :member)
        )

      # When
      alice_memberships = Ash.read!(Membership, actor: alice)

      # Then
      assert Enum.all?(alice_memberships, &(&1.user_id == alice.id))

      assert MapSet.new(alice_memberships, & &1.organization_id) ==
               MapSet.new([org_a.id, org_b.id])
    end

    test "global read returns only the actor's own memberships even for an org owner" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _member_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      # When
      global_memberships = Ash.read!(Membership, tenant: nil, actor: owner)

      # Then
      assert Enum.map(global_memberships, & &1.user_id) == [owner.id]
    end

    test "any org member can read all memberships within their organization, while outsiders see none" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      outsider = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      # When
      member_view = Ash.read!(Membership, tenant: org, actor: member)
      outsider_view = Ash.read!(Membership, tenant: org, actor: outsider)

      # Then
      assert MapSet.new(member_view, & &1.user_id) == MapSet.new([owner.id, member.id])
      assert outsider_view == []
    end
  end

  describe "role hierarchy policies" do
    test "owner can add, update roles, and remove any member" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      target = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      # When
      created =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: target.id, role: :admin},
          tenant: org,
          actor: owner
        )
        |> Ash.create!()

      promoted =
        created
        |> Ash.Changeset.for_update(:update, %{role: :owner}, tenant: org, actor: owner)
        |> Ash.update!()

      destroy_result = Ash.destroy(promoted, tenant: org, actor: owner)

      # Then
      assert created.role == :admin
      assert promoted.role == :owner
      assert :ok == destroy_result
    end

    test "admin can add and remove :member, but cannot add/promote/remove :admin or :owner" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      admin = Ash.Generator.generate(AccountsFixtures.user())
      other_admin = Ash.Generator.generate(AccountsFixtures.user())
      new_user = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _admin_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: admin.id, role: :admin)
        )

      other_admin_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: other_admin.id, role: :admin)
        )

      [owner_m] =
        Membership
        |> Ash.read!(tenant: org, actor: owner)
        |> Enum.filter(&(&1.user_id == owner.id))

      # When
      add_member =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: new_user.id, role: :member},
          tenant: org,
          actor: admin
        )
        |> Ash.create()

      add_admin =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: new_user.id, role: :admin},
          tenant: org,
          actor: admin
        )
        |> Ash.create()

      add_owner =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: new_user.id, role: :owner},
          tenant: org,
          actor: admin
        )
        |> Ash.create()

      {:ok, member_m} = add_member

      promote_member =
        member_m
        |> Ash.Changeset.for_update(:update, %{role: :admin}, tenant: org, actor: admin)
        |> Ash.update()

      remove_other_admin = Ash.destroy(other_admin_m, tenant: org, actor: admin)
      remove_owner = Ash.destroy(owner_m, tenant: org, actor: admin)
      remove_member = Ash.destroy(member_m, tenant: org, actor: admin)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = add_admin
      assert {:error, %Ash.Error.Forbidden{}} = add_owner
      assert {:error, %Ash.Error.Forbidden{}} = promote_member
      assert {:error, %Ash.Error.Forbidden{}} = remove_other_admin
      assert {:error, %Ash.Error.Forbidden{}} = remove_owner
      assert :ok == remove_member
    end

    test "member cannot add, update, or remove other members" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      other = Ash.Generator.generate(AccountsFixtures.user())
      stranger = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      _member_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      other_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: other.id, role: :member)
        )

      # When
      create_result =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: stranger.id, role: :member},
          tenant: org,
          actor: member
        )
        |> Ash.create()

      update_result =
        other_m
        |> Ash.Changeset.for_update(:update, %{role: :admin}, tenant: org, actor: member)
        |> Ash.update()

      destroy_result = Ash.destroy(other_m, tenant: org, actor: member)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = create_result
      assert {:error, %Ash.Error.Forbidden{}} = update_result
      assert {:error, %Ash.Error.Forbidden{}} = destroy_result
    end

    test "owner of one organization cannot create, update, or destroy memberships in another organization" do
      # Given
      owner_a = Ash.Generator.generate(AccountsFixtures.user())
      owner_b = Ash.Generator.generate(AccountsFixtures.user())
      member_b = Ash.Generator.generate(AccountsFixtures.user())
      stranger = Ash.Generator.generate(AccountsFixtures.user())
      _org_a = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_a))
      org_b = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_b))

      member_b_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org_b, user_id: member_b.id, role: :member)
        )

      # When
      create_result =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: stranger.id, role: :member},
          tenant: org_b,
          actor: owner_a
        )
        |> Ash.create()

      update_result =
        member_b_m
        |> Ash.Changeset.for_update(:update, %{role: :admin}, tenant: org_b, actor: owner_a)
        |> Ash.update()

      destroy_result = Ash.destroy(member_b_m, tenant: org_b, actor: owner_a)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = create_result
      assert {:error, %Ash.Error.Forbidden{}} = update_result
      assert {:error, %Ash.Error.Forbidden{}} = destroy_result
    end

    test "rejects membership creation when tenant is nil" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      other = Ash.Generator.generate(AccountsFixtures.user())
      _org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      # When
      result =
        Membership
        |> Ash.Changeset.for_create(:create, %{user_id: other.id, role: :member},
          tenant: nil,
          actor: owner
        )
        |> Ash.create()

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = result
    end
  end

  describe "self-leave and last-owner guard" do
    test "any non-last-owner member can leave the organization" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      member = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

      member_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
        )

      # When
      result = Ash.destroy(member_m, tenant: org, actor: member)

      # Then
      assert :ok == result
      assert Ash.read!(Membership, actor: member) == []
    end

    test "prevents demoting or removing the last owner" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))
      [owner_m] = Ash.read!(Membership, tenant: org, actor: owner)

      # When
      demote_result =
        owner_m
        |> Ash.Changeset.for_update(:update, %{role: :admin}, tenant: org, actor: owner)
        |> Ash.update()

      leave_result = Ash.destroy(owner_m, tenant: org, actor: owner)

      # Then
      assert {:error, %Ash.Error.Invalid{}} = demote_result
      assert {:error, %Ash.Error.Invalid{}} = leave_result
    end

    test "allows demoting or removing an owner when another owner exists" do
      # Given
      owner_a = Ash.Generator.generate(AccountsFixtures.user())
      owner_b = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_a))

      owner_b_m =
        Ash.Generator.generate(
          OrganizationsFixtures.membership(tenant: org, user_id: owner_b.id, role: :owner)
        )

      [owner_a_m] =
        Membership
        |> Ash.read!(tenant: org, actor: owner_a)
        |> Enum.filter(&(&1.user_id == owner_a.id))

      # When
      demote_result =
        owner_b_m
        |> Ash.Changeset.for_update(:update, %{role: :admin}, tenant: org, actor: owner_a)
        |> Ash.update()

      # Promote owner_b back to owner so owner_a can self-leave
      {:ok, demoted_b} = demote_result

      _re_promoted =
        demoted_b
        |> Ash.Changeset.for_update(:update, %{role: :owner}, tenant: org, actor: owner_a)
        |> Ash.update!()

      leave_result = Ash.destroy(owner_a_m, tenant: org, actor: owner_a)

      # Then
      assert {:ok, %{role: :admin}} = demote_result
      assert :ok == leave_result
    end
  end
end
