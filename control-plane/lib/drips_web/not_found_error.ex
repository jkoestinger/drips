defmodule DripsWeb.NotFoundError do
  @moduledoc """
  Exception raised when a requested resource or organization is not found.

  Renders HTTP 404 Not Found via `Plug.Exception`.
  """

  defexception message: "not found", plug_status: 404
end
