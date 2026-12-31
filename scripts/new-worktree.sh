#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $0 <branch-name> [base-ref]" >&2
  exit 1
fi

branch="$1"
base_ref="${2:-main}"

repo_root="$(git rev-parse --show-toplevel)"
worktrees_root="$(dirname "$repo_root")/drips-worktrees"
slug="${branch//\//-}"
worktree_path="$worktrees_root/$slug"

mkdir -p "$worktrees_root"

if git -C "$repo_root" show-ref --verify --quiet "refs/heads/$branch"; then
  git -C "$repo_root" worktree add "$worktree_path" "$branch"
else
  git -C "$repo_root" worktree add -b "$branch" "$worktree_path" "$base_ref"
fi

git -C "$worktree_path" config core.hooksPath .githooks

for dir in deps _build; do
  src="$repo_root/control-plane/$dir"
  dst="$worktree_path/control-plane/$dir"
  if [[ -d "$src" && ! -e "$dst" ]]; then
    cp -a --reflink=auto "$src" "$dst"
  fi
done

echo "$worktree_path"
