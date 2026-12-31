defmodule Credo.Check.Drips.UseBaseResourceExtensionTest do
  use Credo.Test.Case

  alias Credo.Check.Drips.UseBaseResourceExtension

  test "passes when an Ash.Resource includes Drips.Resource.Base in extensions" do
    # Given
    source = """
    defmodule MyApp.Item do
      use Ash.Resource,
        domain: MyApp.Catalog,
        extensions: [Drips.Resource.Base]
    end
    """

    # When
    issues =
      source
      |> to_source_file()
      |> run_check(UseBaseResourceExtension)

    # Then
    refute_issues(issues)
  end

  test "passes when Drips.Resource.Base is included alongside other extensions" do
    # Given
    source = """
    defmodule MyApp.User do
      use Ash.Resource,
        domain: MyApp.Accounts,
        extensions: [AshAuthentication, Drips.Resource.Base]
    end
    """

    # When
    issues =
      source
      |> to_source_file()
      |> run_check(UseBaseResourceExtension)

    # Then
    refute_issues(issues)
  end

  test "passes for modules that do not use Ash.Resource" do
    # Given
    source = """
    defmodule MyApp.PlainModule do
      def hello, do: :world
    end
    """

    # When
    issues =
      source
      |> to_source_file()
      |> run_check(UseBaseResourceExtension)

    # Then
    refute_issues(issues)
  end

  test "reports an issue when Ash.Resource has no extensions option" do
    # Given
    source = """
    defmodule MyApp.Item do
      use Ash.Resource,
        domain: MyApp.Catalog
    end
    """

    # When
    issues =
      source
      |> to_source_file()
      |> run_check(UseBaseResourceExtension)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 2
      assert issue.trigger == "use Ash.Resource"
    end)
  end

  test "reports an issue when Ash.Resource extensions omit Drips.Resource.Base" do
    # Given
    source = """
    defmodule MyApp.User do
      use Ash.Resource,
        domain: MyApp.Accounts,
        extensions: [AshAuthentication]
    end
    """

    # When
    issues =
      source
      |> to_source_file()
      |> run_check(UseBaseResourceExtension)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 2
    end)
  end

  test "reports an issue when use Ash.Resource is called with no options" do
    # Given
    source = """
    defmodule MyApp.Bare do
      use Ash.Resource
    end
    """

    # When
    issues =
      source
      |> to_source_file()
      |> run_check(UseBaseResourceExtension)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 2
    end)
  end
end
