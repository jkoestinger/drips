defmodule Credo.Check.Drips.TestGivenWhenThenTest do
  use Credo.Test.Case

  alias Credo.Check.Drips.TestGivenWhenThen

  @test_file "test/drips/example_test.exs"

  test "passes for a non-trivial test with Given, When, and Then comments" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "adds two numbers" do
        # Given
        a = 1
        b = 2

        # When
        result = a + b

        # Then
        assert result == 3
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    refute_issues(issues)
  end

  test "passes for a non-trivial test with only When and Then comments" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "fetches home page", %{conn: conn} do
        # When
        conn = get(conn, "/")

        # Then
        assert conn.status == 200
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    refute_issues(issues)
  end

  test "passes for collapsed section comments using slash, ampersand, or comma" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "collapsed given/when" do
        # Given / When
        result = 1 + 2

        # Then
        assert result == 3
      end

      test "collapsed when & then" do
        # Given
        a = 1

        # When & Then
        assert a + 1 == 2
        assert a + 2 == 3
      end

      test "collapsed given, when, then" do
        # Given, When, Then
        a = 1
        assert a == 1
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    refute_issues(issues)
  end

  test "passes for trivial single-expression tests without comments" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "renders 404" do
        assert 1 + 1 == 2
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    refute_issues(issues)
  end

  test "ignores non-test files" do
    # Given
    source = """
    defmodule Example do
      test "not a test file" do
        a = 1
        assert a == 1
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file("lib/drips/example.ex")
      |> run_check(TestGivenWhenThen)

    # Then
    refute_issues(issues)
  end

  test "reports an issue for a non-trivial test missing Given/When/Then comments" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "GET /", %{conn: conn} do
        conn = get(conn, "/")
        assert conn.status == 200
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 4
    end)
  end

  test "reports an issue when Then is missing" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "missing then" do
        # Given
        a = 1

        # When
        assert a == 1
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 4
    end)
  end

  test "reports an issue when sections are in backwards order" do
    # Given
    source = """
    defmodule ExampleTest do
      use ExUnit.Case

      test "out of order" do
        # Then
        a = 1

        # When
        assert a == 1
      end
    end
    """

    # When
    issues =
      source
      |> to_source_file(@test_file)
      |> run_check(TestGivenWhenThen)

    # Then
    assert_issue(issues, fn issue ->
      assert issue.line_no == 4
    end)
  end
end
