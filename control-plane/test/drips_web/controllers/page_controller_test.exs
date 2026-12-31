defmodule DripsWeb.PageControllerTest do
  use DripsWeb.ConnCase

  test "GET /", %{conn: conn} do
    # When
    conn = get(conn, ~p"/")

    # Then
    assert html_response(conn, 200) =~ "Peace of mind from prototype to production"
  end
end
