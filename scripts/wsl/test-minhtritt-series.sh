#!/usr/bin/env bash
# Read-only-to-real-device check: how much of the public 7.3.5 lemonades patch
# series applies to an otherwise clean upstream v7.3.10 tree?  Works only in the
# disposable /home/river/op9r/refapply worktree.
set -u
TREE="${TREE:-/home/river/op9r/refapply}"
PATCHES="${PATCHES:-/mnt/d/GitHub/op9r-ref-lemonades-linux/patches/linux}"
cd "$TREE"
if [ -n "$(git status --porcelain)" ]; then
	echo "refapply is not clean; refusing to stack patches" >&2
	exit 2
fi
applied=0
failed=0
while IFS= read -r p; do
	p="${p%$'\r'}"
	case "$p" in ''|'#'*) continue;; esac
	if git apply --check "$PATCHES/$p" 2>/tmp/op9r-apply-error; then
		git apply "$PATCHES/$p"
		echo "APPLY OK   $p"
		applied=$((applied + 1))
	else
		echo "APPLY FAIL $p"
		sed -n '1,18p' /tmp/op9r-apply-error
		failed=$((failed + 1))
		break
	fi
done < "$PATCHES/series"
echo "SUMMARY applied=$applied failed=$failed"
git status --short | head -n 30
