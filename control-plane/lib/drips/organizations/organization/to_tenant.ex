defimpl Ash.ToTenant, for: Drips.Organizations.Organization do
  def to_tenant(%{id: id}, _resource), do: id
end
