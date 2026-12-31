defmodule Drips.Organizations.Organization.Checks.ActorIsUser do
  @moduledoc """
  Policy check verifying that the actor is an authenticated `Drips.Accounts.User`.
  """

  use Ash.Policy.SimpleCheck

  alias Drips.Accounts.User

  @impl Ash.Policy.Check
  def describe(_opts), do: "actor is an authenticated user"

  @impl Ash.Policy.SimpleCheck
  def match?(%User{}, _context, _opts), do: true
  def match?(_actor, _context, _opts), do: false
end
