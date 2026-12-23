#!/usr/bin/env bash
# Replace the earlier shared-object-store worktree with a standalone clone of
# the pristine upstream Linux v7.3.10 tag. No K40S/Y700/Nura patches are present.
set -euo pipefail
OLD=/home/river/op9r/linux
SRC=/home/river/y700/linux
EXPECTED=ea5adf2e9e933a41805de530979d773340ee0cc0

if [ ! -f "$OLD/Makefile" ]; then
	echo "expected existing build tree not found: $OLD" >&2
	exit 2
fi
if ! git -C "$SRC" worktree list --porcelain | grep -qxF "worktree $OLD"; then
	echo "$OLD is not the registered throwaway worktree" >&2
	exit 3
fi

# Only the old worktree created by this project is removed; Y700's branch and
# checkout remain untouched.
git -C "$SRC" worktree remove --force "$OLD"
rm -rf "$OLD"

# Independent repo (its own .git directory), cloning only the upstream tag from
# the already-local, verified upstream tag object.
git clone --branch v7.3.10 --depth 1 "file://$SRC" "$OLD"
git -C "$OLD" remote set-url origin \
	https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git

head="$(git -C "$OLD" rev-parse HEAD)"
[ "$head" = "$EXPECTED" ]
[ -d "$OLD/.git" ] && [ ! -f "$OLD/.git" ]
[ -z "$(git -C "$OLD" status --porcelain)" ]
grep -q '^VERSION = 7$' "$OLD/Makefile"
grep -q '^PATCHLEVEL = 3$' "$OLD/Makefile"
grep -q '^SUBLEVEL = 10$' "$OLD/Makefile"
echo "CLEAN TREE OK"
echo "HEAD=$head"
echo "status=$(git -C "$OLD" status --porcelain | wc -l) dirty entries"
echo "gitdir=$(git -C "$OLD" rev-parse --git-dir)"
echo "version=$(make -s -C "$OLD" kernelversion 2>/dev/null || true)"
