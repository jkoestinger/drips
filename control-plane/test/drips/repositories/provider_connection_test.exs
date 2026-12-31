defmodule Drips.Repositories.ProviderConnectionTest do
  use Drips.DataCase, async: false

  alias Ash.Resource.Info
  alias Drips.AccountsFixtures
  alias Drips.GitHubTestHelpers
  alias Drips.OrganizationsFixtures
  alias Drips.Repositories.GitHub
  alias Drips.Repositories.ProviderConnection

  defp create_org_with_roles do
    owner = Ash.Generator.generate(AccountsFixtures.user())
    admin = Ash.Generator.generate(AccountsFixtures.user())
    member = Ash.Generator.generate(AccountsFixtures.user())
    outsider = Ash.Generator.generate(AccountsFixtures.user())
    org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner))

    _admin_m =
      Ash.Generator.generate(
        OrganizationsFixtures.membership(tenant: org, user_id: admin.id, role: :admin)
      )

    _member_m =
      Ash.Generator.generate(
        OrganizationsFixtures.membership(tenant: org, user_id: member.id, role: :member)
      )

    %{owner: owner, admin: admin, member: member, outsider: outsider, org: org}
  end

  defp valid_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        provider: :github,
        external_id: "123456",
        external_account_id: "987654",
        account_name: "acme-corp",
        account_type: :organization,
        installed_at: DateTime.utc_now(),
        provider_metadata: %{
          "repository_selection" => "selected",
          "html_url" => "https://github.com/organizations/acme-corp/settings/installations/123456"
        }
      },
      overrides
    )
  end

  describe "multitenancy configuration" do
    test "uses attribute-based multitenancy with global? true" do
      # When
      strategy = Info.multitenancy_strategy(ProviderConnection)
      attribute = Info.multitenancy_attribute(ProviderConnection)
      global? = Info.multitenancy_global?(ProviderConnection)

      # Then
      assert strategy == :attribute
      assert attribute == :organization_id
      assert global? == true
    end
  end

  describe "uniqueness and multi-connection support" do
    test "allows multiple connections for the same organization" do
      # Given
      %{owner: owner, org: org} = create_org_with_roles()

      # When
      first =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "1001"}),
          tenant: org,
          actor: owner
        )
        |> Ash.create!()

      second =
        ProviderConnection
        |> Ash.Changeset.for_create(
          :create,
          valid_attrs(%{external_id: "1002", account_name: "acme-personal", account_type: :user}),
          tenant: org,
          actor: owner
        )
        |> Ash.create!()

      # Then
      connections = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      assert MapSet.new(connections, & &1.id) == MapSet.new([first.id, second.id])
      assert first.status == :active
    end

    test "rejects duplicate (provider, external_id) across two different organizations" do
      # Given
      owner_a = Ash.Generator.generate(AccountsFixtures.user())
      owner_b = Ash.Generator.generate(AccountsFixtures.user())
      org_a = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_a))
      org_b = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner_b))

      _existing =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "55555"}),
          tenant: org_a,
          actor: owner_a
        )
        |> Ash.create!()

      # When
      result =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "55555"}),
          tenant: org_b,
          actor: owner_b
        )
        |> Ash.create()

      # Then
      assert {:error, %Ash.Error.Invalid{}} = result
    end
  end

  describe "policies" do
    test "owner, admin, and member can read connections in their org, while outsider and global reads return empty" do
      # Given
      %{owner: owner, admin: admin, member: member, outsider: outsider, org: org} =
        create_org_with_roles()

      connection =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(), tenant: org, actor: owner)
        |> Ash.create!()

      # When
      owner_list = Ash.read!(ProviderConnection, tenant: org, actor: owner)
      admin_list = Ash.read!(ProviderConnection, tenant: org, actor: admin)
      member_list = Ash.read!(ProviderConnection, tenant: org, actor: member)
      outsider_list = Ash.read!(ProviderConnection, tenant: org, actor: outsider)
      global_list = Ash.read!(ProviderConnection, tenant: nil, actor: owner)

      # Then
      assert Enum.map(owner_list, & &1.id) == [connection.id]
      assert Enum.map(admin_list, & &1.id) == [connection.id]
      assert Enum.map(member_list, & &1.id) == [connection.id]
      assert outsider_list == []
      assert global_list == []
    end

    test "owner and admin can create, update, and disconnect connections, while raw :destroy is forbidden" do
      # Given
      GitHubTestHelpers.configure_github_app()

      Req.Test.stub(GitHub, fn conn ->
        assert conn.method == "DELETE"
        Plug.Conn.send_resp(conn, 204, "")
      end)

      %{owner: owner, admin: admin, org: org} = create_org_with_roles()

      # When
      owner_created =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "2001"}),
          tenant: org,
          actor: owner
        )
        |> Ash.create!()

      admin_created =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "2002"}),
          tenant: org,
          actor: admin
        )
        |> Ash.create!()

      owner_updated =
        owner_created
        |> Ash.Changeset.for_update(:update, %{account_name: "acme-renamed", status: :suspended},
          tenant: org,
          actor: owner
        )
        |> Ash.update!()

      admin_updated =
        admin_created
        |> Ash.Changeset.for_update(:update, %{account_name: "admin-renamed"},
          tenant: org,
          actor: admin
        )
        |> Ash.update!()

      raw_destroy = Ash.destroy(owner_updated, tenant: org, actor: owner)

      owner_disconnect =
        Ash.destroy(owner_updated, action: :disconnect, tenant: org, actor: owner)

      admin_disconnect =
        Ash.destroy(admin_updated, action: :disconnect, tenant: org, actor: admin)

      # Then
      assert owner_updated.account_name == "acme-renamed"
      assert owner_updated.status == :suspended
      assert admin_updated.account_name == "admin-renamed"
      assert {:error, %Ash.Error.Forbidden{}} = raw_destroy
      assert :ok == owner_disconnect
      assert :ok == admin_disconnect
    end

    test "member and outsider cannot create, update, or disconnect connections" do
      # Given
      %{owner: owner, member: member, outsider: outsider, org: org} = create_org_with_roles()

      connection =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(), tenant: org, actor: owner)
        |> Ash.create!()

      # When
      member_create =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "3001"}),
          tenant: org,
          actor: member
        )
        |> Ash.create()

      outsider_create =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(%{external_id: "3002"}),
          tenant: org,
          actor: outsider
        )
        |> Ash.create()

      member_update =
        connection
        |> Ash.Changeset.for_update(:update, %{account_name: "hacked"},
          tenant: org,
          actor: member
        )
        |> Ash.update()

      outsider_update =
        connection
        |> Ash.Changeset.for_update(:update, %{account_name: "hacked"},
          tenant: org,
          actor: outsider
        )
        |> Ash.update()

      member_disconnect = Ash.destroy(connection, action: :disconnect, tenant: org, actor: member)

      outsider_disconnect =
        Ash.destroy(connection, action: :disconnect, tenant: org, actor: outsider)

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = member_create
      assert {:error, %Ash.Error.Forbidden{}} = outsider_create
      assert {:error, %Ash.Error.Forbidden{}} = member_update
      assert {:error, %Ash.Error.Forbidden{}} = outsider_update
      assert {:error, %Ash.Error.Forbidden{}} = member_disconnect
      assert {:error, %Ash.Error.Forbidden{}} = outsider_disconnect
    end

    test "forbids create when tenant is nil" do
      # Given
      %{owner: owner} = create_org_with_roles()

      # When
      result =
        ProviderConnection
        |> Ash.Changeset.for_create(:create, valid_attrs(), tenant: nil, actor: owner)
        |> Ash.create()

      # Then
      assert {:error, %Ash.Error.Forbidden{}} = result
    end
  end
end
