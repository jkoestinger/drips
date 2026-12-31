defmodule Credo.Check.Drips.IndexBelongsToForeignKeysTest do
  use Credo.Test.Case

  alias Credo.Check.Drips.IndexBelongsToForeignKeys

  test "passes when belongs_to foreign key has a custom index" do
    # Given
    source = """
    defmodule MyApp.Membership do
      use Ash.Resource,
        domain: MyApp.Organizations,
        data_layer: AshPostgres.DataLayer,
        extensions: [Drips.Resource.Base]

      postgres do
        table "memberships"
        repo MyApp.Repo

        custom_indexes do
          index [:user_id]
        end
      end

      relationships do
        belongs_to :user, MyApp.User, allow_nil?: false
      end
    end
    """

    # When
    issues = source |> to_source_file() |> run_check(IndexBelongsToForeignKeys)

    # Then
    refute_issues(issues)
  end

  test "passes when belongs_to foreign key is the leading column of an identity" do
    # Given
    source = """
    defmodule MyApp.Profile do
      use Ash.Resource,
        domain: MyApp.Accounts,
        data_layer: AshPostgres.DataLayer,
        extensions: [Drips.Resource.Base]

      identities do
        identity :unique_user, [:user_id]
      end

      relationships do
        belongs_to :user, MyApp.User, allow_nil?: false
      end
    end
    """

    # When
    issues = source |> to_source_file() |> run_check(IndexBelongsToForeignKeys)

    # Then
    refute_issues(issues)
  end

  test "passes when custom source_attribute is indexed" do
    # Given
    source = """
    defmodule MyApp.Run do
      use Ash.Resource,
        domain: MyApp.Builds,
        data_layer: AshPostgres.DataLayer,
        extensions: [Drips.Resource.Base]

      postgres do
        table "runs"
        repo MyApp.Repo

        custom_indexes do
          index [:triggered_by_id]
        end
      end

      relationships do
        belongs_to :triggered_by, MyApp.User do
          source_attribute :triggered_by_id
        end
      end
    end
    """

    # When
    issues = source |> to_source_file() |> run_check(IndexBelongsToForeignKeys)

    # Then
    refute_issues(issues)
  end

  test "passes for non-AshPostgres resources" do
    # Given
    source = """
    defmodule MyApp.Ephemeral do
      use Ash.Resource,
        domain: MyApp.Tmp,
        data_layer: Ash.DataLayer.Ets,
        extensions: [Drips.Resource.Base]

      relationships do
        belongs_to :user, MyApp.User
      end
    end
    """

    # When
    issues = source |> to_source_file() |> run_check(IndexBelongsToForeignKeys)

    # Then
    refute_issues(issues)
  end

  test "reports an issue when belongs_to foreign key is unindexed" do
    # Given
    source = """
    defmodule MyApp.Build do
      use Ash.Resource,
        domain: MyApp.Builds,
        data_layer: AshPostgres.DataLayer,
        extensions: [Drips.Resource.Base]

      relationships do
        belongs_to :user, MyApp.User, allow_nil?: false
      end
    end
    """

    # When
    issues = source |> to_source_file() |> run_check(IndexBelongsToForeignKeys)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 8
      assert issue.trigger == "belongs_to :user"
    end)
  end

  test "reports an issue when belongs_to foreign key is only a trailing column in a composite identity" do
    # Given
    source = """
    defmodule MyApp.Membership do
      use Ash.Resource,
        domain: MyApp.Organizations,
        data_layer: AshPostgres.DataLayer,
        extensions: [Drips.Resource.Base]

      identities do
        identity :unique_org_user, [:organization_id, :user_id]
      end

      relationships do
        belongs_to :user, MyApp.User, allow_nil?: false
      end
    end
    """

    # When
    issues = source |> to_source_file() |> run_check(IndexBelongsToForeignKeys)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 12
      assert issue.trigger == "belongs_to :user"
    end)
  end
end
