defmodule Credo.Check.Drips.UseBaseResourceExtension do
  @moduledoc false

  use Credo.Check,
    category: :design,
    base_priority: :high,
    explanations: [
      check: """
      All Ash resources in Drips must include `Drips.Resource.Base` in their
      `extensions:` list.

      If a resource does not want the default UUIDv7 `:id` primary key or
      `:inserted_at` / `:updated_at` timestamps, opt out explicitly via the
      `base` DSL section:

          use Ash.Resource,
            extensions: [Drips.Resource.Base]

          base do
            primary_key? false
            timestamps? false
          end
      """
    ]

  @doc false
  @impl Credo.Check
  def run(%SourceFile{} = source_file, params) do
    issue_meta = IssueMeta.for(source_file, params)
    Credo.Code.prewalk(source_file, &traverse(&1, &2, issue_meta))
  end

  defp traverse(
         {:use, meta, [{:__aliases__, _, [:Ash, :Resource]} | rest]} = ast,
         issues,
         issue_meta
       ) do
    if includes_base_extension?(rest) do
      {ast, issues}
    else
      issue =
        format_issue(
          issue_meta,
          message: "Ash resources must include `Drips.Resource.Base` in `extensions:`.",
          trigger: "use Ash.Resource",
          line_no: meta[:line]
        )

      {ast, [issue | issues]}
    end
  end

  defp traverse(ast, issues, _issue_meta), do: {ast, issues}

  defp includes_base_extension?([opts]) when is_list(opts) do
    case Keyword.get(opts, :extensions) do
      extensions when is_list(extensions) ->
        Enum.any?(extensions, &base_extension?/1)

      _ ->
        false
    end
  end

  defp includes_base_extension?(_), do: false

  defp base_extension?({:__aliases__, _, [:Drips, :Resource, :Base]}), do: true
  defp base_extension?(_), do: false
end
