# GitLab-style `/:org_slug/` and `/-/` URL namespacing

Organization-scoped routes in the control plane live directly at `/:org_slug/...`, and all non-organization application routes (authentication, AshAdmin, Oban, LiveDashboard, etc.) live under `/-/...`, with `/` remaining the root landing route. Because `-` is not a valid `Organization.slug`, `/-/` is the single namespace separator between application routes and organization routes.

## Considered Options

- **Prefixed org routes (`/orgs/:org_slug/...`)**: avoids any collision with root routes, at the cost of noisier URLs for every organization resource.
- **Subdomain routing (`<org_slug>.drips.ci`)**: clean URLs, but requires wildcard DNS, wildcard TLS certificates, and extra local development and self-hosted setup.

## Consequences

- All non-organization routes must be mounted under `/-/` (e.g., `/-/sign-in`, `/-/auth`, `/-/admin`), never as new top-level paths.
- Top-level Phoenix Endpoint paths (`live`, `assets`) are reserved in the `Organization.slug` validator so they cannot shadow an organization.
- Unauthenticated requests to `/:org_slug/...` redirect to `/-/sign-in` before looking up the organization; authenticated requests to unknown slugs or non-member organizations return `404 Not Found` to avoid slug enumeration.
