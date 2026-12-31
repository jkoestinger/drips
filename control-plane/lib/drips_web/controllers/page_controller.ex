defmodule DripsWeb.PageController do
  use DripsWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
