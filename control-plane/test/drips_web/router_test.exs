defmodule DripsWeb.RouterTest do
  use DripsWeb.ConnCase, async: true

  describe "non-organization /-/ routes" do
    test "serves root landing page at /" do
      # When
      conn = get(build_conn(), ~p"/")

      # Then
      assert html_response(conn, 200)
    end

    test "serves sign-in, register, and reset routes under /-/" do
      # When
      sign_in_conn = get(build_conn(), ~p"/-/sign-in")
      register_conn = get(build_conn(), ~p"/-/register")
      reset_conn = get(build_conn(), ~p"/-/reset")

      # Then
      assert html_response(sign_in_conn, 200)
      assert html_response(register_conn, 200)
      assert html_response(reset_conn, 200)
    end
  end

  describe "DripsWeb.LiveUserAuth" do
    test "redirects unauthenticated LiveView mounts to /-/sign-in" do
      # Given
      socket = %Phoenix.LiveView.Socket{
        assigns: %{__changed__: %{}, current_user: nil}
      }

      # When
      result = DripsWeb.LiveUserAuth.on_mount(:live_user_required, %{}, %{}, socket)

      # Then
      assert {:halt, %{redirected: {:redirect, %{to: "/-/sign-in"}}}} = result
    end
  end
end
