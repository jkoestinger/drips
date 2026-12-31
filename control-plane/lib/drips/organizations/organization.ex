defmodule Drips.Organizations.Organization do
  @moduledoc """
  Top-level ownership and isolation boundary in Drips.
  """

  use Ash.Resource,
    otp_app: :drips,
    domain: Drips.Organizations,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Drips.Resource.Base]

  alias Drips.Accounts.User
  alias Drips.Organizations.Membership
  alias Drips.Organizations.Organization.Changes.NormalizeSlug
  alias Drips.Organizations.Organization.Checks.ActorIsUser
  alias Drips.Organizations.Organization.Validations.ValidSlug
  alias Drips.Repositories

  require Ash.Query

  postgres do
    table "organizations"
    repo Drips.Repo
  end

  base do
    multitenancy?(false)
  end

  actions do
    defaults [:read]

    read :by_slug do
      get_by :slug
    end

    create :create do
      primary? true
      accept [:name, :slug]

      change NormalizeSlug
      validate ValidSlug

      change after_action(fn _changeset, organization, context ->
               case context.actor do
                 %User{id: user_id} ->
                   Membership
                   |> Ash.Changeset.for_create(:create, %{user_id: user_id, role: :owner},
                     tenant: organization,
                     authorize?: false
                   )
                   |> Ash.create()
                   |> case do
                     {:ok, _membership} -> {:ok, organization}
                     {:error, error} -> {:error, error}
                   end

                 _ ->
                   {:ok, organization}
               end
             end)
    end

    update :update do
      primary? true
      accept [:name, :slug]
      require_atomic? false

      change NormalizeSlug
      validate ValidSlug
    end

    destroy :destroy do
      primary? true
      require_atomic? false

      change before_action(fn changeset, _context ->
               __MODULE__
               |> Ash.Query.filter(id == ^changeset.data.id)
               |> Ash.Query.lock("FOR UPDATE")
               |> Ash.read_one!(authorize?: false)

               Repositories.teardown_for_organization(changeset.data)

               Membership
               |> Ash.bulk_destroy!(:destroy_for_organization, %{},
                 tenant: changeset.data,
                 authorize?: false
               )

               changeset
             end)
    end
  end

  policies do
    policy action(:create) do
      authorize_if ActorIsUser
    end

    policy action_type(:read) do
      authorize_if expr(exists(memberships, user_id == ^actor(:id)))
    end

    policy action_type([:update, :destroy]) do
      authorize_if expr(exists(memberships, user_id == ^actor(:id) and role == :owner))
    end
  end

  attributes do
    attribute :name, :string do
      allow_nil? false
      public? true
    end

    attribute :slug, :ci_string do
      allow_nil? false
      public? true
    end
  end

  relationships do
    has_many :memberships, Membership
  end

  identities do
    identity :unique_slug, [:slug]
  end
end
