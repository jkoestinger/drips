defmodule Drips.Organizations.AdminTest do
  use Drips.DataCase, async: true

  alias Drips.AccountsFixtures
  alias Drips.OrganizationsFixtures

  describe "AshAdmin tenant search callback" do
    test "configures AshAdmin in typeahead mode" do
      # When
      mode = AshAdmin.tenant_mode()

      # Then
      assert mode == :typeahead
    end

    test "returns formatted %{label, value} entries for empty search" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())

      acme =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(actor: owner, name: "Acme Corp", slug: "acme")
        )

      beta =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(actor: owner, name: "Beta Labs", slug: "beta")
        )

      # When
      results = AshAdmin.search_tenants("")

      # Then
      assert %{label: "Acme Corp (acme)", value: acme.id} in results
      assert %{label: "Beta Labs (beta)", value: beta.id} in results
    end

    test "filters organizations case-insensitively by name or slug" do
      # Given
      owner = Ash.Generator.generate(AccountsFixtures.user())

      acme =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(actor: owner, name: "Acme Corp", slug: "acme-ci")
        )

      beta =
        Ash.Generator.generate(
          OrganizationsFixtures.organization(actor: owner, name: "Beta Labs", slug: "beta-ops")
        )

      # When
      by_name = AshAdmin.search_tenants("ACME")
      by_slug = AshAdmin.search_tenants("ops")
      by_id = AshAdmin.search_tenants(acme.id)

      # Then
      assert by_name == [%{label: "Acme Corp (acme-ci)", value: acme.id}]
      assert by_slug == [%{label: "Beta Labs (beta-ops)", value: beta.id}]
      assert by_id == [%{label: "Acme Corp (acme-ci)", value: acme.id}]
    end
  end
end
