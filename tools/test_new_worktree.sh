#!/bin/sh
# tools/new_worktree.sh against a throwaway repository: tools/test_new_worktree.sh
set -eu
script=$(cd "$(dirname "$0")" && pwd)/new_worktree.sh
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

main=$tmp/repo
items=Sources/GogglesCore/Resources/items.json
git init -q -b dev "$main"
cd "$main"
printf 'local/\n%s\n' "$items" >.gitignore
mkdir -p "$(dirname "$items")" local/war local/diag-a local/yaco-1
echo read >"$(dirname "$items")/README.txt"
echo catalog >"$items"
echo war >local/war/light.txt
git add -A
git commit -qm "chore(test): start"

fail() { echo "FAIL: $*" >&2; echo "$out" >&2; exit 1; }
run() { code=0; out=$("$script" "$@" 2>&1) || code=$?; }
linked() { [ -L "$1/$2" ] && [ "$(readlink "$1/$2")" = "$main/$2" ] || fail "$2 is not linked"; }
tree=$main-worktrees/one

run one
[ "$code" = 0 ] || fail "new worktree"
[ "$(git -C "$tree" branch --show-current)" = feat/one ] || fail "branch"
for p in $items local/war local/diag-a local/yaco-1; do linked "$tree" "$p"; done
[ ! -L "$tree/local" ] || fail "local/ itself must be the worktree's own"
case $out in *"skipped: Tests/"*) ;; *) fail "a missing file is not said" ;; esac

run one
[ "$code" != 0 ] || fail "a slug that exists must stop"

# Broken: one link gone, one dangling, one pointing elsewhere.
rm "$tree/local/war" "$tree/local/diag-a" "$tree/$items"
ln -s "$tmp/gone" "$tree/local/diag-a"
ln -s "$main/.gitignore" "$tree/$items"
run one --relink
[ "$code" = 0 ] || fail "relink of a broken one"
for p in $items local/war local/diag-a; do linked "$tree" "$p"; done

rm "$tree/$items"
echo other >"$tree/$items"
rm "$tree/local/war"
mkdir "$tree/local/war"
echo mine >"$tree/local/war/mine.txt"
rm "$tree/local/diag-a"
run one --relink
[ "$code" != 0 ] || fail "a differing file must stop"
[ "$(cat "$tree/$items")" = other ] && [ -f "$tree/local/war/mine.txt" ] || fail "something real was removed"
linked "$tree" local/diag-a

rm -r "$tree/local/war"
cp "$main/$items" "$tree/$items"
run one --relink
[ "$code" = 0 ] || fail "identical file"
case $out in *"identical copy replaced: $items"*) ;; *) fail "the replacement is not said" ;; esac
linked "$tree" "$items"

# local/ linked whole by hand: the files in it are the main checkout's own and must survive.
rm -r "$tree/local"
ln -s "$main/local" "$tree/local"
echo ts >"$main/local/assess.ts"
run one --relink
[ "$code" = 0 ] && [ -f "$main/local/assess.ts" ] && [ ! -L "$main/local/assess.ts" ] && [ -f "$main/local/war/light.txt" ] || fail "a linked local/ damaged the main checkout"

run none --relink
[ "$code" != 0 ] || fail "relink of no worktree"
git -C "$main" branch other
run two --branch other
[ "$code" = 0 ] && [ "$(git -C "$main-worktrees/two" branch --show-current)" = other ] || fail "existing branch"

echo "new_worktree: all tests passed"
