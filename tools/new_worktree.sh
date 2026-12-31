#!/bin/sh
# Make or repair a worktree at <main checkout>-worktrees/<slug> and link into it the ignored files that a run reads.
# Usage: tools/new_worktree.sh <slug> (--issue <N> | --no-issue) [--branch <name>] [--base <ref>]
#        tools/new_worktree.sh <slug> --relink
#   --issue   the issue the branch is for, saved as git config branch.<name>.issue (not looked up on GitHub)
#   --no-issue  for work that has no issue; a saved number stays
#   --branch  default feat/<slug>; an existing branch is checked out as it is
#   --base    where a new branch starts, default dev
#   --relink  the worktree exists: only make the links, for one made by hand or missing a newer file
#
# Linked from the main checkout (inputs that are read, too large or too private to copy, and in no commit):
#   Sources/GogglesCore/Resources/items.json        the item catalog; without it the app and the tools read no item
#   Tests/GogglesCoreTests/Fixtures/yaco_reference.json  without it the tests of the formulas skip
#   local/assess.ts, local/yaco*                    what the two files above are built from
#   local/diag-*, recording-*, screens-*, stills, war, rank, raid   the player's captures, read by tests and tools
#   local/builds, local/wishlists                   fetched sheets and the player's lists
# The tools that write these files run in the main checkout and stop elsewhere (tools/guard_write.sh).
#
# Not linked, each worktree its own: .build, build/, the generated Xcode project, and the rest of local/
# (local/replay, local/stitch, logs and scratch), which runs write and would overwrite for one another.
#
# A real file or folder is never removed, except a file byte-identical to the main checkout's, which becomes a link.
set -eu

die() { echo "new_worktree: $*" >&2; exit 1; }
usage() { /usr/bin/sed -n '2,10s/^# \{0,1\}//p' "$0"; }

slug='' branch='' base=dev relink='' issue='' no_issue=''
while [ $# -gt 0 ]; do
    case $1 in
        -h | --help) usage; exit 0 ;;
        --branch) [ $# -ge 2 ] || die "--branch needs a name"; branch=$2; shift ;;
        --base) [ $# -ge 2 ] || die "--base needs a ref"; base=$2; shift ;;
        --relink) relink=1 ;;
        --issue)
            [ $# -ge 2 ] || die "--issue needs a number"
            case $2 in '' | 0* | *[!0-9]*) die "--issue needs a positive whole number, not $2" ;; esac
            issue=$2
            shift
            ;;
        --no-issue) no_issue=1 ;;
        -*) echo "new_worktree: unknown option $1" >&2; usage >&2; exit 2 ;;
        *) [ -z "$slug" ] || die "one slug only"; slug=$1 ;;
    esac
    shift
done
[ -n "$slug" ] || { usage >&2; exit 2; }
case $slug in
    */* | .*) die "a slug is a folder name, not $slug" ;;
esac
if [ -n "$relink" ]; then
    [ -z "$issue$no_issue" ] || die "--relink takes neither --issue nor --no-issue"
elif { [ -z "$issue" ] && [ -z "$no_issue" ]; } || { [ -n "$issue" ] && [ -n "$no_issue" ]; }; then
    die "give one of --issue <N> and --no-issue: tools/new_worktree.sh $slug --issue <N>"
fi

common=$(git rev-parse --path-format=absolute --git-common-dir) || die "not in a git checkout"
main=$(dirname "$common")
tree=$main-worktrees/$slug

if [ -n "$relink" ]; then
    [ -d "$tree" ] || die "no worktree at $tree"
    [ "$(git -C "$tree" rev-parse --path-format=absolute --git-common-dir)" -ef "$common" ] &&
        [ "$(git -C "$tree" rev-parse --show-toplevel)" -ef "$tree" ] || die "$tree is not a worktree of $main"
else
    [ ! -e "$tree" ] || die "$tree exists; use --relink to repair it"
    branch=${branch:-feat/$slug}
    if git -C "$main" show-ref --verify --quiet "refs/heads/$branch"; then
        git -C "$main" worktree add --quiet "$tree" "$branch"
    else
        git -C "$main" worktree add --quiet -b "$branch" "$tree" "$base"
    fi
    [ -z "$issue" ] || git -C "$main" config "branch.$branch.issue" "$issue"
    echo "worktree $tree on $branch"
fi

# The folder, or one above it, is the main checkout: asked of the file system, not of the spelling.
in_main() {
    at=$1
    while [ ! -d "$at" ]; do at=$(dirname "$at"); done
    at=$(cd -P "$at" && pwd -P)
    while [ "$at" != / ]; do
        [ ! "$at" -ef "$main" ] || return 0
        at=$(dirname "$at")
    done
    return 1
}
# Both name the same folder entry, whatever either of them points at.
same_entry() { [ "$(dirname "$1")" -ef "$(dirname "$2")" ] && [ "$(basename "$1")" = "$(basename "$2")" ]; }
# Where a link points, as a path that works from here.
points_at() {
    to=$(readlink "$1")
    case $to in /*) echo "$to" ;; *) echo "$(dirname "$1")/$to" ;; esac
}

blocked=0
link() {
    src=$main/$1 dst=$tree/$1
    [ -e "$src" ] || { echo "not in the main checkout, skipped: $1"; return; }
    # A folder above dst may lead into the main checkout: what stands there is the main checkout's, and stays.
    if in_main "$(dirname "$dst")"; then
        echo "already the main checkout's: $1"
        return
    fi
    # The main checkout's entry may itself point here, and then this is what it needs.
    if [ -L "$src" ] && same_entry "$(points_at "$src")" "$dst"; then
        echo "IN THE WAY, left as it is: $1 (the main checkout links to it)"
        blocked=1
        return
    fi
    if [ -L "$dst" ]; then
        ! same_entry "$(points_at "$dst")" "$src" || { echo "already linked: $1"; return; }
        rm "$dst"
    elif [ -e "$dst" ]; then
        if [ -f "$dst" ] && [ ! "$dst" -ef "$src" ] && cmp -s "$src" "$dst"; then
            rm "$dst"
            echo "identical copy replaced: $1"
        else
            echo "IN THE WAY, left as it is: $1 (differs from the main checkout or is a folder; move it and run --relink)"
            blocked=1
            return
        fi
    fi
    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
    echo "linked: $1"
}

link Sources/GogglesCore/Resources/items.json
link Tests/GogglesCoreTests/Fixtures/yaco_reference.json
for path in assess.ts 'yaco*' 'diag-*' 'recording-*' 'screens-*' stills war rank raid builds wishlists; do
    found=''
    # shellcheck disable=SC2231  # the pattern is meant to expand
    for src in "$main"/local/$path; do
        [ -e "$src" ] || continue
        found=1
        link "local/${src##*/}"
    done
    [ -n "$found" ] || echo "not in the main checkout, skipped: local/$path"
done

[ "$blocked" = 0 ] || die "some paths were not linked, see IN THE WAY above"
