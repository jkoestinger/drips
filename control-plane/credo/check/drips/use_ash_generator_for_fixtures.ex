defmodule Credo.Check.Drips.UseAshGeneratorForFixtures do
  @moduledoc false

  use Credo.Check,
    category: :design,
    base_priority: :normal,
    explanations: [
      check: """
      Test fixtures and factories must `use Ash.Generator` instead of hand-rolling
      records or calling `Repo.insert` / `Repo.insert!` directly in tests.

      Define generators using `Ash.Generator` (e.g. `changeset_generator/3`,
      `action_input/3`, `seed_generator/2`) so test data goes through Ash
      validations, defaults, and resource contracts.
      """
    ]

  @test_path_regex ~r/(^|\/)test\//
  @fixture_path_regex ~r/(^|\/)test\/support\/(fixtures|factories)\//
  @fixture_module_suffixes ["Fixtures", "Fixture", "Factories", "Factory"]

  @doc false
  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    if Regex.match?(@test_path_regex, filename) do
      issue_meta = IssueMeta.for(source_file, params)

      source_file
      |> Credo.Code.prewalk(&traverse(&1, &2, filename, issue_meta))
      |> Enum.reverse()
    else
      []
    end
  end

  defp traverse(
         {:defmodule, meta, [{:__aliases__, _, parts}, [do: body]]} = ast,
         issues,
         filename,
         issue_meta
       ) do
    if fixture_module?(parts, filename) and not uses_ash_generator?(body) do
      module_name = Enum.join(parts, ".")

      issue =
        format_issue(
          issue_meta,
          message: "Test fixture/factory module `#{module_name}` must `use Ash.Generator`.",
          trigger: module_name,
          line_no: meta[:line]
        )

      {ast, [issue | issues]}
    else
      {ast, issues}
    end
  end

  defp traverse(
         {{:., meta, [{:__aliases__, _, repo_parts}, fun]}, _, _args} = ast,
         issues,
         _filename,
         issue_meta
       )
       when fun in [:insert, :insert!] do
    if List.last(repo_parts) == :Repo do
      issue =
        format_issue(
          issue_meta,
          message:
            "Avoid direct `Repo.#{fun}` calls in tests; use `Ash.Generator` fixtures instead.",
          trigger: "Repo.#{fun}",
          line_no: meta[:line]
        )

      {ast, [issue | issues]}
    else
      {ast, issues}
    end
  end

  defp traverse(ast, issues, _filename, _issue_meta), do: {ast, issues}

  defp fixture_module?(parts, filename) do
    last_name = parts |> List.last() |> to_string()

    Enum.any?(@fixture_module_suffixes, &String.ends_with?(last_name, &1)) or
      Regex.match?(@fixture_path_regex, filename)
  end

  defp uses_ash_generator?(body) do
    {_ast, found?} =
      Macro.prewalk(body, false, fn
        {:use, _, [{:__aliases__, _, [:Ash, :Generator]} | _]} = node, _acc ->
          {node, true}

        node, acc ->
          {node, acc}
      end)

    found?
  end
end
