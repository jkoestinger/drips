# Instance-level GitHub App for `ProviderConnection`

The control plane connects Organizations to GitHub through a single instance-level GitHub App configured via runtime environment variables (`app_id`, `app_slug`, `client_id`, `client_secret`, private key PEM, and webhook secret). Each `Drips.Repositories.ProviderConnection` represents one installation of that app (`provider: :github`, globally unique `[:provider, :external_id]` keyed on `installation_id`), verified on setup callback via GitHub's OAuth user-to-server flow (`GET /user/installations`) using a signed `state` parameter before discarding the user token. Short-lived installation access tokens (1h TTL) are minted on demand and cached in memory, never persisted to Postgres.

## Considered Options

- **Per-Organization BYO GitHub App**: allows each Organization to register its own GitHub App (including GitHub Enterprise Server instances), but requires per-tenant encrypted private-key and webhook-secret storage, per-connection webhook routing, and heavier onboarding.
- **Hybrid (instance app + optional BYO app)**: supports both SaaS and custom GHES deployments, at the cost of maintaining two credential, callback, and webhook-verification paths from day one.

## Consequences

- No long-lived GitHub credentials or private keys are stored per Organization in Postgres.
- All GitHub setup callbacks and webhooks terminate at fixed app-level endpoints under `/-/` (`GET /-/providers/github/callback` and `POST /-/webhooks/github`) per ADR-0002.
- A single GitHub App installation can belong to at most one Drips Organization at a time, while one Drips Organization may hold multiple `ProviderConnection`s.
- Supporting per-Organization custom GitHub Apps or GitHub Enterprise Server later will require extending `ProviderConnection` with encrypted app credentials and per-connection webhook routing.
