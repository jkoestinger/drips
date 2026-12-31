# Attribute-based multitenancy keyed by `organization_id`

The control plane uses Ash attribute-based multitenancy enabled by default via `Drips.Resource.Base`, keyed on a private `organization_id` (UUIDv7 foreign key to `organizations.id`) rather than schema-based multitenancy or `organization_slug`. `Organization` implements `Ash.ToTenant` returning `organization.id`, while `Organization.slug` is resolved to an `Organization` once at the request boundary.

## Considered Options

- **Schema-based multitenancy (`strategy :context`)**: stronger database-level isolation, but adds per-tenant migration overhead and complicates cross-organization queries such as listing a user's memberships.
- **Slug-based attribute (`organization_slug`)**: lets callers pass raw slugs directly as Ash tenants, but renaming a slug requires cascading updates across every tenant-scoped table or forbidding slug renames.

## Consequences

- Renaming an `Organization.slug` is a single-row update with zero cascading foreign-key changes.
- Global resources (`Drips.Accounts.User`, `Drips.Accounts.Token`, `Drips.Organizations.Organization`) explicitly opt out via `base do multitenancy? false end`, while cross-organization resources like `Drips.Organizations.Membership` opt into `global? true`.
