defmodule DripsWeb.LiveOrganizationAuthTest do
  use Drips.DataCase, async: true

  alias Drips.AccountsFixtures
  alias Drips.OrganizationsFixtures
  alias DripsWeb.LiveOrganizationAuth
  alias DripsWeb.NotFoundError

  defp build_socket(current_user) do
    %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, current_user: current_user}
    }
  end

  describe "on_mount :require_organization" do
    test "redirects unauthenticated visitors to /-/sign-in without checking org_slug" do
      # Given
      socket = build_socket(nil)

      # When
      result =
        LiveOrganizationAuth.on_mount(
          :require_organization,
          %{"org_slug" => "nonexistent"},
          %{},
          socket
        )

      # Then
      assert {:halt, %{redirected: {:redirect, %{to: "/-/sign-in"}}}} = result
    end

    test "assigns current_organization and current_membership for authenticated member" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      org = Ash.Generator.generate(OrganizationsFixtures.organization(actor: owner, slug: "acme"))
      socket = build_socket(owner)

      # When
      {:cont, socket} =
        LiveOrganizationAuth.on_mount(
          :require_organization,
          %{"org_slug" => "acme"},
          %{},
          socket
        )

      # Then
      assert socket.assigns.current_organization.id == org.id
      assert socket.assigns.current_membership.user_id == owner.id
      assert socket.assigns.current_membership.organization_id == org.id
      assert socket.assigns.current_membership.role == :owner
    end

    test "raises 404 NotFoundError for unknown org_slug" do
      # Given
      user = Ash.Generator.generate(AccountsFixtures.user())
      socket = build_socket(user)

      # When / Then
      error =
        assert_raise NotFoundError, fn ->
          LiveOrganizationAuth.on_mount(
            :require_organization,
            %{"org_slug" => "does-not-exist"},
            %{},
            socket
          )
        end

      assert Plug.Exception.status(error) == 404
    end

    test "raises 404 NotFoundError when authenticated user is not a member of the organization" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())
      outsider = Ash.Generator.generate(AccountsFixtures.user())

      _org =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(actor: owner, slug: "private-org")
        )

      socket = build_socket(outsider)

      # When / Then
      error =
        assert_raise NotFoundError, fn ->
          LiveOrganizationAuth.on_mount(
            :require_organization,
            %{"org_slug" => "private-org"},
            %{},
            socket
          )
        end

      assert Plug.Exception.status(error) == 404
    end
  end
end
