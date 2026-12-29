#!/bin/sh
# Every tool that writes asks this first and writes to what it answers: tools/guard_write.sh PATH...
# Prints each path made absolute, one a line, so that a later cd cannot make the written path another than the checked one.
# Fails when a path is, or lies under, a link into the main checkout, as tools/new_worktree.sh makes them,
# so that a run in a worktree cannot change the shared files by accident.
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -eu
common=$(git -C "$(dirname "$0")" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
main=$(dirname "$common")

# Is it the main checkout or under it? Asked of the file system (-ef), so that no spelling of a path matters.
in_main() {
    up=$1
    while [ -n "$up" ]; do
        [ ! "$up" -ef "$main" ] || return 0
        up=${up%/*}
    done
    return 1
}
refuse() {
    echo "not written: $1 is a link into the main checkout; run this in $main" >&2
    exit 1
}

# The path is followed one step at a time, as the system does for a write, since a chain of links can pass through the
# main checkout and end outside it. Refused: a link that lives outside the main checkout and whose target goes into it.
for path; do
    case $path in
        /*) full=$path ;;
        *) full=$PWD/$path ;;
    esac
    rest=${full#/}
    at='' hops=0 tail=-1 # tail: how much of rest is left when such a link's target is used up; -1 outside one
    while [ -n "$rest" ]; do
        [ "${#rest}" -gt "$tail" ] || tail=-1
        name=${rest%%/*}
        case $rest in
            */*) after=${rest#*/} ;;
            *) after='' ;;
        esac
        case $name in
            '' | .) ;;
            ..) at=${at%/*} ;;
            *)
                if [ -L "$at/$name" ]; then
                    hops=$((hops + 1))
                    [ "$hops" -le 40 ] || refuse "$path"
                    to=$(readlink "$at/$name")
                    [ "$tail" -ge 0 ] || in_main "$at" || tail=${#after}
                    case $to in /*) at='' to=${to#/} ;; esac
                    rest=$to${after:+/$after}
                    continue
                fi
                at=$at/$name
                ;;
        esac
        [ "$tail" -lt 0 ] || ! in_main "$at" || refuse "$path"
        rest=$after
    done
    set -- "$@" "$full"
    shift
done
printf '%s\n' "$@"
