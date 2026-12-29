#!/bin/sh
# Every tool that writes asks this first: tools/guard_write.sh PATH...
# Fails when a path is, or lies under, a link into the main checkout, as tools/new_worktree.sh makes them,
# so that a run in a worktree cannot change the shared files by accident.
set -eu
common=$(git -C "$(dirname "$0")" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
main=$(cd "$(dirname "$common")" && pwd -P)
for path; do
    case $path in
        /*) part=$path ;;
        *) part=$PWD/$path ;;
    esac
    while [ "$part" != / ]; do
        if [ -L "$part" ]; then
            to=$(realpath "$part" 2>/dev/null) || to=$(readlink "$part")
            case $to/ in
                "$main"/*)
                    echo "not written: $path is a link into the main checkout; run this in $main" >&2
                    exit 1
                    ;;
            esac
        fi
        part=$(dirname "$part")
    done
done
