defmodule DripsWeb.Plugs.CacheBodyReader do
  @moduledoc """
  Custom `Plug.Parsers` body reader that preserves the raw request body in
  `conn.assigns[:raw_body]` for the GitHub webhook endpoint requiring HMAC
  signature verification.
  """

  @spec read_body(Plug.Conn.t(), keyword()) ::
          {:ok, binary(), Plug.Conn.t()}
          | {:more, binary(), Plug.Conn.t()}
          | {:error, term()}
  def read_body(%Plug.Conn{path_info: ["-", "webhooks", "github"]} = conn, opts) do
    case Plug.Conn.read_body(conn, opts) do
      {:ok, body, conn} ->
        raw_body = (conn.assigns[:raw_body] || "") <> body
        {:ok, body, Plug.Conn.assign(conn, :raw_body, raw_body)}

      {:more, body, conn} ->
        raw_body = (conn.assigns[:raw_body] || "") <> body
        {:more, body, Plug.Conn.assign(conn, :raw_body, raw_body)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def read_body(conn, opts) do
    Plug.Conn.read_body(conn, opts)
  end
end
