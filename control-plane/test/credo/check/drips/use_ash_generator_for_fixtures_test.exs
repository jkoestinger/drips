defmodule Credo.Check.Drips.UseAshGeneratorForFixturesTest do
  use Credo.Test.Case

  alias Credo.Check.Drips.UseAshGeneratorForFixtures

  test "passes when a fixture module uses Ash.Generator" do
    # Given
    source = """
    defmodule Drips.AccountsFixtures do
      use Ash.Generator

      def user(opts \\\\ []) do
        seed_generator(%Drips.Accounts.User{}, overrides: opts)
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file("test/support/fixtures/accounts_fixtures.ex")
      |> run_check(UseAshGeneratorForFixtures)

    # Then
    refute_issues(issues)
  end

  test "passes for non-fixture modules in test/ without Repo.insert" do
    # Given
    source = """
    defmodule Drips.DataCase do
      use ExUnit.CaseTemplate
    end
    """

    # When
    issues =
      source
      |> to_source_file("test/support/data_case.ex")
      |> run_check(UseAshGeneratorForFixtures)

    # Then
    refute_issues(issues)
  end

  test "ignores files outside test/" do
    # Given
    source = """
    defmodule Drips.SomeFactory do
      def build(struct), do: Drips.Repo.insert!(struct)
    end
    """

    # When
    issues =
      source
      |> to_source_file("lib/drips/some_factory.ex")
      |> run_check(UseAshGeneratorForFixtures)

    # Then
    refute_issues(issues)
  end

  test "reports an issue when a module ending in Fixtures does not use Ash.Generator" do
    # Given
    source = """
    defmodule Drips.AccountsFixtures do
      def user_fixture, do: %{email: "a@example.com"}
    end
    """

    # When
    issues =
      source
      |> to_source_file("test/support/accounts_fixtures.ex")
      |> run_check(UseAshGeneratorForFixtures)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 1
    end)
  end

  test "reports an issue when a module in test/support/factories/ does not use Ash.Generator" do
    # Given
    source = """
    defmodule Drips.TestHelpers do
      def build_user, do: %{email: "a@example.com"}
    end
    """

    # When
    issues =
      source
      |> to_source_file("test/support/factories/user.ex")
      |> run_check(UseAshGeneratorForFixtures)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 1
    end)
  end

  test "reports an issue for direct Repo.insert and Repo.insert! calls in test files" do
    # Given
    source = """
    defmodule Drips.UserTest do
      use ExUnit.Case

      test "creates user" do
        Drips.Repo.insert(%User{})
        Repo.insert!(%User{})
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file("test/drips/user_test.exs")
      |> run_check(UseAshGeneratorForFixtures)

    # Then
    assert_issues(issues, fn found ->
      assert length(found) == 2
      assert Enum.map(found, & &1.line_no) == [5, 6]
    end)
  end
end
