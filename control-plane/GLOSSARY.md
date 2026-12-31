# Control Plane

The Elixir/Phoenix/Ash application that manages users, organizations, CI configuration, and job orchestration.

## Language

**Organization**:
The top-level ownership and isolation boundary in Drips that owns CI resources (such as projects, pipelines, and runners).
_Avoid_: Tenant, Workspace, Team, Account

**Membership**:
The association linking a User to an Organization with a specific Role.
_Avoid_: Member, OrgUser

**Role**:
The permission level (`owner`, `admin`, or `member`) a User holds within an Organization.
_Avoid_: Permission, AccessLevel

**ProviderConnection**:
An Organization's authenticated link to an external repository platform (such as a GitHub App installation).
_Avoid_: RepositoryConnection, VcsConnection, GitConnection, Integration
