defmodule Drips.Organizations.Membership do
  @moduledoc """
  Association linking a `Drips.Accounts.User` to a `Drips.Organizations.Organization`
  with a specific `Drips.Organizations.Role`.
  """

  use Ash.Resource,
    otp_app: :drips,
    domain: Drips.Organizations,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Drips.Resource.Base]

  alias Drips.Accounts.User
  alias Drips.Organizations.Membership.Changes.PreventRemovingLastOwner
  alias Drips.Organizations.Membership.Checks.CanCreateMembership
  alias Drips.Organizations.Role

  postgres do
    table "memberships"
    repo Drips.Repo

    custom_indexes do
      index [:user_id]
    end
  end

  base do
    global? true
  end

  actions do
    defaults [:read]

    create :create do
      primary? true
      accept [:user_id, :role]
    end

    update :update do
      primary? true
      accept [:role]
      require_atomic? false

      change PreventRemovingLastOwner
    end

    destroy :destroy do
      primary? true
      require_atomic? false

      change PreventRemovingLastOwner
    end

    destroy :destroy_for_organization
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(user_id == ^actor(:id))

      authorize_if expr(
                     not is_nil(^tenant()) and
                       exists(organization.memberships, user_id == ^actor(:id))
                   )
    end

    policy action(:create) do
      authorize_if CanCreateMembership
    end

    policy action(:update) do
      authorize_if expr(
                     exists(
                       organization.memberships,
                       user_id == ^actor(:id) and role == :owner
                     )
                   )
    end

    policy action(:destroy) do
      authorize_if expr(user_id == ^actor(:id))

      authorize_if expr(
                     exists(
                       organization.memberships,
                       user_id == ^actor(:id) and role == :owner
                     )
                   )

      authorize_if expr(
                     role == :member and
                       exists(
                         organization.memberships,
                         user_id == ^actor(:id) and role == :admin
                       )
                   )
    end
  end

  attributes do
    attribute :role, Role do
      allow_nil? false
      public? true
    end
  end

  relationships do
    belongs_to :user, User do
      allow_nil? false
      public? true
      attribute_type :uuid_v7
    end
  end

  identities do
    identity :unique_organization_user, [:organization_id, :user_id]
  end
end
