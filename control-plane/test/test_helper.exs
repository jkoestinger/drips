if is_nil(Process.whereis(Credo.Supervisor)) do
  {:ok, _} = Application.ensure_all_started(:credo)
end

ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Drips.Repo, :manual)
