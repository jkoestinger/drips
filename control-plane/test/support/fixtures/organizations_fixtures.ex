defmodule Drips.OrganizationsFixtures do
  @moduledoc false

  use Ash.Generator

  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization

  def organization(opts \\ []) do
    {actor, overrides} = Keyword.pop(opts, :actor)

    changeset_generator(
      Organization,
      :create,
      defaults: [
        name: sequence(:org_name, &"Organization #{&1}"),
        slug: sequence(:org_slug, &"org-#{&1}")
      ],
      overrides: overrides,
      actor: actor,
      authorize?: not is_nil(actor)
    )
  end

  def membership(opts \\ []) do
    {tenant, opts} = Keyword.pop!(opts, :tenant)
    {actor, overrides} = Keyword.pop(opts, :actor)

    changeset_generator(
      Membership,
      :create,
      defaults: [
        role: :member
      ],
      overrides: overrides,
      tenant: tenant,
      actor: actor,
      authorize?: not is_nil(actor)
    )
  end
end
