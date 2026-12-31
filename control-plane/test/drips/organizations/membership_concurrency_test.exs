defmodule Drips.Organizations.MembershipConcurrencyTest do
  use ExUnit.Case, async: false

  alias Drips.Accounts.Token
  alias Drips.Accounts.User
  alias Drips.AccountsFixtures
  alias Drips.Organizations.Membership
  alias Drips.OrganizationsFixtures
  alias Drips.Repo
  alias Ecto.Adapters.SQL.Sandbox

  import Ecto.Query, only: [from: 2]

  require Ash.Query

  setup do
    Sandbox.mode(Repo, :auto)

    on_exit(fn ->
      Sandbox.mode(Repo, :manual)
    end)

    :ok
  end

  describe "concurrent last-owner guard" do
    test "serializes concurrent leaves so at least one owner always remains" do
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
        |> Ash.Query.filter(user_id == ^owner_a.id)
        |> Ash.read!(tenant: org, actor: owner_a)

      on_exit(fn ->
        _ = Ash.destroy(org, authorize?: false)
        user_ids = [owner_a.id, owner_b.id]

        Repo.delete_all(
          from(t in Token, where: t.subject in ^Enum.map(user_ids, &"user?id=#{&1}"))
        )

        Repo.delete_all(from(u in User, where: u.id in ^user_ids))
      end)

      # When
      task_a = Task.async(fn -> Ash.destroy(owner_a_m, tenant: org, actor: owner_a) end)
      task_b = Task.async(fn -> Ash.destroy(owner_b_m, tenant: org, actor: owner_b) end)
      results = [Task.await(task_a), Task.await(task_b)]

      remaining_owners =
        Membership
        |> Ash.Query.filter(role == :owner)
        |> Ash.read!(tenant: org, authorize?: false)

      # Then
      assert Enum.count(results, &(&1 == :ok)) == 1
      assert Enum.count(results, &match?({:error, %Ash.Error.Invalid{}}, &1)) == 1
      assert length(remaining_owners) == 1
    end
  end
end
