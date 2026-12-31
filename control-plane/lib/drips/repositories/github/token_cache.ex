defmodule Drips.Repositories.GitHub.TokenCache do
  @moduledoc """
  In-memory ETS cache for short-lived GitHub App installation access tokens.

  Tokens are refreshed automatically when within 5 minutes of expiry and are
  never persisted to Postgres. Per-key eviction generations prevent an in-flight
  mint from re-populating the cache if `evict/1` or `clear/0` ran concurrently.
  """

  use GenServer

  alias Drips.Repositories.GitHub.Client

  @table :drips_github_installation_tokens
  @refresh_buffer_seconds 300

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts \\ []) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  @doc """
  Returns a cached installation access token or mints a fresh one if missing
  or within the 5-minute early-refresh buffer.
  """
  @spec get_token(String.t() | integer(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def get_token(installation_id, opts \\ []) do
    key = to_string(installation_id)
    now = Keyword.get(opts, :now, DateTime.utc_now())

    case lookup_fresh(key, now) do
      {:ok, token} ->
        {:ok, token}

      :miss ->
        generation = current_generation(key)

        with {:ok, %{token: token, expires_at: expires_at}} <-
               Client.create_installation_access_token(key, opts) do
          GenServer.call(__MODULE__, {:put_if_current, key, generation, token, expires_at})
          {:ok, token}
        end
    end
  end

  @doc """
  Evicts a cached installation access token and bumps its eviction generation.
  """
  @spec evict(String.t() | integer()) :: :ok
  def evict(installation_id) do
    GenServer.call(__MODULE__, {:evict, to_string(installation_id)})
  end

  @doc """
  Clears all cached installation access tokens and bumps the global generation.
  """
  @spec clear() :: :ok
  def clear do
    GenServer.call(__MODULE__, :clear)
  end

  @impl GenServer
  def init(state) do
    :ets.new(@table, [:named_table, :set, :protected, read_concurrency: true])
    :ets.insert(@table, {:clear_gen, 0})
    {:ok, state}
  end

  @impl GenServer
  def handle_call({:put_if_current, key, expected_gen, token, expires_at}, _from, state) do
    if current_generation(key) == expected_gen do
      :ets.insert(@table, {{:token, key}, token, expires_at})
    end

    {:reply, :ok, state}
  end

  def handle_call({:evict, key}, _from, state) do
    :ets.delete(@table, {:token, key})
    :ets.update_counter(@table, {:gen, key}, {2, 1}, {{:gen, key}, 0})
    {:reply, :ok, state}
  end

  def handle_call(:clear, _from, state) do
    clear_gen = :ets.update_counter(@table, :clear_gen, {2, 1}, {:clear_gen, 0})
    :ets.delete_all_objects(@table)
    :ets.insert(@table, {:clear_gen, clear_gen})
    {:reply, :ok, state}
  end

  defp lookup_fresh(key, now) do
    refresh_cutoff = DateTime.add(now, @refresh_buffer_seconds, :second)

    case :ets.lookup(@table, {:token, key}) do
      [{{:token, ^key}, token, expires_at}] ->
        if DateTime.compare(refresh_cutoff, expires_at) == :lt do
          {:ok, token}
        else
          :miss
        end

      [] ->
        :miss
    end
  end

  defp current_generation(key) do
    clear_gen =
      case :ets.lookup(@table, :clear_gen) do
        [{:clear_gen, gen}] -> gen
        [] -> 0
      end

    key_gen =
      case :ets.lookup(@table, {:gen, key}) do
        [{{:gen, ^key}, gen}] -> gen
        [] -> 0
      end

    {clear_gen, key_gen}
  end
end
