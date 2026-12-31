defmodule Credo.Check.Drips.TestGivenWhenThen do
  @moduledoc false

  use Credo.Check,
    category: :readability,
    base_priority: :normal,
    explanations: [
      check: """
      Non-trivial ExUnit tests (2+ statements in the `test` block) must structure
      their body with `# Given`, `# When`, and `# Then` section comments in order.

      Trivial single-expression tests may omit the comments, and sections may be
      collapsed (e.g. `# Given / When`, `# When / Then`, `# Given / When / Then`).
      At minimum, `When` and `Then` must be present in valid order.
      """
    ]

  @test_file_regex ~r/(^|\/)test\/.*_test\.exs$/
  @section_comment_regex ~r/^#\s*((?:given|when|then)(?:\s*(?:\/|&|,)\s*(?:given|when|then))*)(?:\s|$|:)/i
  @section_order %{given: 1, when: 2, then: 3}

  @doc false
  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    if Regex.match?(@test_file_regex, filename) do
      issue_meta = IssueMeta.for(source_file, params)
      source = Credo.SourceFile.source(source_file)

      case Code.string_to_quoted_with_comments(source, token_metadata: true, columns: true) do
        {:ok, ast, comments} ->
          {_ast, issues} =
            Macro.prewalk(ast, [], &traverse(&1, &2, comments, issue_meta))

          Enum.reverse(issues)

        {:error, _} ->
          []
      end
    else
      []
    end
  end

  defp traverse({:test, meta, [_name, [do: body]]} = ast, issues, comments, issue_meta) do
    {ast, check_test_body(meta, body, comments, issue_meta, issues)}
  end

  defp traverse({:test, meta, [_name, _context, [do: body]]} = ast, issues, comments, issue_meta) do
    {ast, check_test_body(meta, body, comments, issue_meta, issues)}
  end

  defp traverse(ast, issues, _comments, _issue_meta), do: {ast, issues}

  defp check_test_body(meta, {:__block__, _, statements}, comments, issue_meta, issues)
       when length(statements) >= 2 do
    do_line = get_in(meta, [:do, :line]) || meta[:line]
    end_line = get_in(meta, [:end, :line]) || do_line

    sections =
      comments
      |> Enum.filter(&(&1.line >= do_line and &1.line <= end_line))
      |> Enum.sort_by(& &1.line)
      |> Enum.flat_map(&parse_section_comment(&1.text))

    case validate_sections(sections) do
      :ok ->
        issues

      {:error, message} ->
        issue =
          format_issue(
            issue_meta,
            message: message,
            trigger: "test",
            line_no: meta[:line]
          )

        [issue | issues]
    end
  end

  defp check_test_body(_meta, _body, _comments, _issue_meta, issues), do: issues

  defp parse_section_comment(text) do
    case Regex.run(@section_comment_regex, String.trim(text)) do
      [_, header] ->
        header
        |> String.downcase()
        |> String.split(~r/\s*(?:\/|&|,)\s*/)
        |> Enum.map(&String.to_existing_atom/1)

      _ ->
        []
    end
  end

  defp validate_sections(sections) do
    cond do
      not (:when in sections and :then in sections) ->
        {:error,
         "Non-trivial tests must include `# Given` / `# When` / `# Then` comments (at minimum `When` and `Then`)."}

      not valid_order?(sections) ->
        {:error,
         "Test section comments must follow `# Given` -> `# When` -> `# Then` order without going backwards."}

      true ->
        :ok
    end
  end

  defp valid_order?(sections) do
    sections
    |> Enum.map(&Map.fetch!(@section_order, &1))
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.all?(fn [a, b] -> a <= b end)
  end
end
