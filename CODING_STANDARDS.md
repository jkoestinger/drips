# Coding Standards

Repository-wide coding standards for Drips. Subproject-specific standards live in their own directories:

- Control plane (Elixir / Phoenix / Ash): [`control-plane/CODING_STANDARDS.md`](control-plane/CODING_STANDARDS.md)

## Commit Messages (Gitmoji)

All new commit subject lines must start with a Unicode [gitmoji](https://gitmoji.dev/) emoji followed by a single space and a non-empty description:

```text
✨ Add user registration
🐛 Fix token expiration check
♻️ Extract base resource Spark extension
✅ Add unit tests for commit-msg hook
📝 Document coding standards
🔧 Configure Credo strict checks
```

### Rules

- **Unicode emoji only**: use the Unicode emoji (e.g. `✨`), not `:sparkles:` shortcodes.
- **Single space + non-empty subject**: e.g. `✨ Add feature` (not `✨Add feature` or `✨ `).
- **Git auto-generated messages are allowed**: `Merge ...`, `Revert ...`, `fixup! ...`, `squash! ...`, and `amend! ...` bypass the check.
- **Not retroactive**: applies to new commits going forward; existing history is unchanged.

### Enforcement

Enforced locally by [`.githooks/commit-msg`](.githooks/commit-msg). Ensure git is configured to use the repository hooks directory:

```bash
git config core.hooksPath .githooks
```
