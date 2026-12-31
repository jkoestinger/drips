# Control Plane Coding Standards

Elixir / Phoenix / Ash coding standards for `control-plane/`. Repository-wide standards (such as gitmoji commit messages) live in [`../CODING_STANDARDS.md`](../CODING_STANDARDS.md).

All rules below are enforced by Credo (`mix credo --strict`) and run automatically via `mix precommit` and `mix check`.

---

## 1. Test Fixtures Must Use `Ash.Generator`

### Rationale

Hand-rolling structs or calling `Repo.insert` / `Repo.insert!` directly in tests bypasses Ash actions, validations, defaults, and resource contracts. Using [`Ash.Generator`](https://hexdocs.pm/ash/Ash.Generator.html) keeps test data aligned with your resources and composable across tests.

### Standard

- Every test fixture or factory module (modules named `*Fixture`, `*Fixtures`, `*Factory`, `*Factories`, or placed in `test/support/fixtures/` or `test/support/factories/`) must `use Ash.Generator`.
- Do not call `Repo.insert` or `Repo.insert!` directly inside `test/`.

```elixir
defmodule Drips.AccountsFixtures do
  use Ash.Generator

  def user(opts \\ []) do
    changeset_generator(
      Drips.Accounts.User,
      :register_with_password,
      defaults: [
        email: sequence(:email, &"user#{&1}@example.com"),
        password: "password123",
        password_confirmation: "password123"
      ],
      overrides: opts
    )
  end
end
```

### Enforcement

- Custom Credo check: `Credo.Check.Drips.UseAshGeneratorForFixtures` (`credo/check/drips/use_ash_generator_for_fixtures.ex`).
- Runs on `mix credo --strict` / `mix precommit`.

---

## 2. Test Cases Must Follow Given / When / Then

### Rationale

Explicit `# Given`, `# When`, and `# Then` sections separate test setup, the action under test, and assertions. This makes test intent immediately scannable and discourages tangled, multi-purpose tests.

### Standard

- Every non-trivial `test "..." do ... end` block (2 or more top-level statements) in `test/**/*_test.exs` must include section comments (`# Given`, `# When`, `# Then`) in order.
- At minimum, `When` and `Then` must be present in valid order (`Given` -> `When` -> `Then`, never backwards).
- Sections may be collapsed when natural (e.g. `# Given / When`, `# When / Then`, `# Given / When / Then`, using `/`, `&`, or `,`).
- Trivial single-expression tests may omit the comments entirely.

```elixir
# Non-trivial test with explicit sections
test "adds a uuid_v7 :id primary key" do
  # When
  id_attr = Info.attribute(DefaultResource, :id)
  primary_key = Info.primary_key(DefaultResource)

  # Then
  assert primary_key == [:id]
  assert id_attr.type == Ash.Type.UUIDv7
end

# Trivial single-expression test (comments optional)
test "renders 404.html" do
  assert render_to_string(DripsWeb.ErrorHTML, "404", "html", []) == "Not Found"
end
```

### Enforcement

- Custom Credo check: `Credo.Check.Drips.TestGivenWhenThen` (`credo/check/drips/test_given_when_then.ex`).
- Runs on `mix credo --strict` / `mix precommit`.

---

## 3. All Ash Resources Must Use `Drips.Resource.Base`

### Rationale

Every resource in Drips should share consistent primary key (`uuid_v7_primary_key :id`), timestamp (`create_timestamp :inserted_at`, `update_timestamp :updated_at`), and attribute-based multitenancy (`organization_id`) conventions by default, while still allowing explicit opt-out for global or special resources (such as `Drips.Accounts.User`, `Drips.Accounts.Token`, and `Drips.Organizations.Organization`).

### Standard

- Every `use Ash.Resource` module must include `Drips.Resource.Base` in its `extensions:` list.
- By default, `Drips.Resource.Base` adds:
  - `uuid_v7_primary_key :id`
  - `create_timestamp :inserted_at`
  - `update_timestamp :updated_at`
  - `belongs_to :organization, Drips.Organizations.Organization, allow_nil?: false, public?: false, attribute_type: :uuid_v7`
  - `multitenancy` with `strategy :attribute`, `attribute :organization_id`, and `global? false`
- Any default can be configured or opted out explicitly via the `base` DSL section (`primary_key?`, `timestamps?`, `multitenancy?`, `global?`):

```elixir
defmodule Drips.Accounts.User do
  use Ash.Resource,
    otp_app: :drips,
    domain: Drips.Accounts,
    data_layer: AshPostgres.DataLayer,
    extensions: [Drips.Resource.Base, AshAuthentication]

  base do
    multitenancy? false
  end
end
```

Opting into global queries on a multitenant resource (e.g. `Drips.Organizations.Membership`):

```elixir
defmodule Drips.Organizations.Membership do
  use Ash.Resource,
    otp_app: :drips,
    domain: Drips.Organizations,
    data_layer: AshPostgres.DataLayer,
    extensions: [Drips.Resource.Base]

  base do
    global? true
  end
end
```

Opting out when a resource manages its own key, timestamps, and is global:

```elixir
defmodule Drips.Accounts.Token do
  use Ash.Resource,
    otp_app: :drips,
    domain: Drips.Accounts,
    data_layer: AshPostgres.DataLayer,
    extensions: [Drips.Resource.Base, AshAuthentication.TokenResource]

  base do
    primary_key? false
    timestamps? false
    multitenancy? false
  end
end
```

### Enforcement

- Base Spark extension: `Drips.Resource.Base` (`lib/drips/resource/base.ex`).
- Custom Credo check: `Credo.Check.Drips.UseBaseResourceExtension` (`credo/check/drips/use_base_resource_extension.ex`).
- Runs on `mix credo --strict` / `mix precommit`.

---

## 4. `belongs_to` Foreign Keys Must Be Indexed

### Rationale

Postgres does not automatically index foreign key columns, and a composite index on `[:organization_id, :user_id]` cannot serve lookups filtered by `user_id` alone. Missing foreign key indexes cause sequential scans on reverse lookups and foreign key delete checks.

### Standard

- Every `belongs_to` relationship on an `AshPostgres.DataLayer` resource must have its foreign key column (`source_attribute`, defaulting to `:<name>_id`) covered as the leading column of an `identity` or a Postgres `custom_indexes` entry (unless `primary_key?: true`).

```elixir
postgres do
  table "memberships"
  repo Drips.Repo

  custom_indexes do
    index [:user_id]
  end
end
```

### Enforcement

- Custom Credo check: `Credo.Check.Drips.IndexBelongsToForeignKeys` (`credo/check/drips/index_belongs_to_foreign_keys.ex`).
- Runs on `mix credo --strict` / `mix precommit`.
