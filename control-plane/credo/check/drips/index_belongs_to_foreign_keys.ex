defmodule Credo.Check.Drips.IndexBelongsToForeignKeys do
  @moduledoc false

  use Credo.Check,
    category: :warning,
    base_priority: :high,
    explanations: [
      check: """
      Postgres does not automatically index foreign key columns. Every `belongs_to`
      relationship on an `AshPostgres.DataLayer` resource must have its foreign key
      column covered as the leading column of an `identity` or a Postgres
      `custom_indexes` entry (or be a `primary_key?: true` relationship).

      Example:

          postgres do
            table "memberships"
            repo Drips.Repo

            custom_indexes do
              index [:user_id]
            end
          end
      """
    ]

  @doc false
  @impl Credo.Check
  def run(%SourceFile{} = source_file, params) do
    issue_meta = IssueMeta.for(source_file, params)

    source_file
    |> Credo.Code.ast()
    |> collect_modules()
    |> Enum.flat_map(&check_module(&1, issue_meta))
  end

  defp collect_modules(ast) do
    {_ast, modules} =
      Macro.prewalk(ast, [], fn
        {:defmodule, _meta, [_alias, [do: body]]} = node, acc ->
          {node, [body | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(modules)
  end

  defp check_module(body, issue_meta) do
    if ash_postgres_resource?(body) do
      indexed_cols = collect_leading_indexed_columns(body)

      body
      |> collect_belongs_to()
      |> Enum.reject(fn rel -> rel.primary_key? or MapSet.member?(indexed_cols, rel.fk) end)
      |> Enum.map(fn rel ->
        format_issue(
          issue_meta,
          message:
            "`belongs_to :#{rel.name}` foreign key `:#{rel.fk}` is not the leading column of any `identity` or `custom_indexes` entry.",
          trigger: "belongs_to :#{rel.name}",
          line_no: rel.line_no
        )
      end)
    else
      []
    end
  end

  defp ash_postgres_resource?(body) do
    {_ast, found?} =
      Macro.prewalk(body, false, fn
        {:use, _meta, [{:__aliases__, _, [:Ash, :Resource]}, opts]} = node, acc
        when is_list(opts) ->
          {node, acc or ash_postgres_data_layer?(opts)}

        node, acc ->
          {node, acc}
      end)

    found?
  end

  defp ash_postgres_data_layer?(opts) do
    match?({:__aliases__, _, [:AshPostgres, :DataLayer]}, Keyword.get(opts, :data_layer))
  end

  defp collect_belongs_to(body) do
    {_ast, rels} =
      Macro.prewalk(body, [], fn
        {:relationships, _meta, [[do: rel_block]]} = node, acc ->
          {node, extract_belongs_to(rel_block) ++ acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(rels)
  end

  defp extract_belongs_to(block) do
    {_ast, rels} =
      Macro.prewalk(block, [], fn
        {:belongs_to, meta, [name, _dest | rest]} = node, acc when is_atom(name) ->
          {fk, primary_key?} = parse_belongs_to_opts(name, rest)
          {node, [%{name: name, fk: fk, primary_key?: primary_key?, line_no: meta[:line]} | acc]}

        node, acc ->
          {node, acc}
      end)

    rels
  end

  defp parse_belongs_to_opts(name, rest) do
    default_fk = :"#{name}_id"
    kw_opts = Enum.find(rest, [], &Keyword.keyword?/1)
    do_block = Keyword.get(kw_opts, :do)

    fk =
      Keyword.get(kw_opts, :source_attribute) ||
        extract_dsl_option(do_block, :source_attribute) ||
        default_fk

    primary_key? =
      Keyword.get(kw_opts, :primary_key?, false) == true or
        extract_dsl_option(do_block, :primary_key?) == true

    {fk, primary_key?}
  end

  defp extract_dsl_option(nil, _key), do: nil

  defp extract_dsl_option(block, key) do
    {_ast, val} =
      Macro.prewalk(block, nil, fn
        {^key, _meta, [value]} = node, _acc -> {node, value}
        node, acc -> {node, acc}
      end)

    val
  end

  defp collect_leading_indexed_columns(body) do
    {_ast, cols} =
      Macro.prewalk(body, MapSet.new(), fn
        {:identities, _meta, [[do: id_block]]} = node, acc ->
          {node, MapSet.union(acc, extract_identity_leading_cols(id_block))}

        {:custom_indexes, _meta, [[do: idx_block]]} = node, acc ->
          {node, MapSet.union(acc, extract_custom_index_leading_cols(idx_block))}

        node, acc ->
          {node, acc}
      end)

    cols
  end

  defp extract_identity_leading_cols(block) do
    {_ast, cols} =
      Macro.prewalk(block, MapSet.new(), fn
        {:identity, _meta, [_name, [first | _] | _]} = node, acc when is_atom(first) ->
          {node, MapSet.put(acc, first)}

        {:identity, _meta, [_name, col | _]} = node, acc when is_atom(col) ->
          {node, MapSet.put(acc, col)}

        node, acc ->
          {node, acc}
      end)

    cols
  end

  defp extract_custom_index_leading_cols(block) do
    {_ast, cols} =
      Macro.prewalk(block, MapSet.new(), fn
        {:index, _meta, [[first | _] | _]} = node, acc when is_atom(first) ->
          {node, MapSet.put(acc, first)}

        {:index, _meta, [col | _]} = node, acc when is_atom(col) ->
          {node, MapSet.put(acc, col)}

        node, acc ->
          {node, acc}
      end)

    cols
  end
end
