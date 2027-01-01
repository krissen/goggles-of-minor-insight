#!/bin/bash
# List what could be cleaned up, and the command for it: tools/cleanup_sweep.sh
# Only reads (no fetch either: remote branches are as of the last one); removing is tools/post_merge_cleanup.sh or a command run by hand.
# A script of its own so that nothing in it can delete. Tested by tools/test_cleanup.sh.
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -uo pipefail

repo=krissen/goggles-of-minor-insight
common=$(git rev-parse --path-format=absolute --git-common-dir) || exit 1
cd "$(dirname "$common")" || exit 1
base=origin/dev
git rev-parse -q --verify "$base" >/dev/null || base=dev
rc=0
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

unset GITHUB_TOKEN
# "<head sha> <number>" per merged PR. shortcut: the newest 1000, page when there are more.
if ! gh pr list -R "$repo" --state merged --limit 1000 --json number,headRefOid -q '.[] | "\(.number) \(.headRefOid)"' >"$tmp/merged"; then
    echo "merged pull requests could not be read: the first group is missing"
    : >"$tmp/merged"
    rc=3
fi

# "<name> <sha> <ref>": local branches, and those of origin that have no local one at the same commit.
git for-each-ref --format='%(refname:short) %(objectname) %(refname)' refs/heads refs/remotes/origin |
    awk '$3 !~ /\/HEAD$/ { n=$1; sub(/^origin\//, "", n); if (n=="dev" || n=="main" || n=="origin") next; if (seen[n" "$2]++) next; print $1, $2, $3 }' >"$tmp/branches"

# Every commit of $1 is in $2: as it is, or by patch.
contained() { local out; out=$(git cherry "$2" "$1") && ! grep -q '^+' <<<"$out"; }

: >"$tmp/done"
echo "== branches (base $base)"
: >"$tmp/open"
while read -r name sha ref; do
    pr=$(awk -v s="$sha" '$2==s{print $1; exit}' "$tmp/merged")
    if [ -n "$pr" ]; then
        echo "$name: head of merged PR #$pr -> tools/post_merge_cleanup.sh $pr"
        echo "$name" >>"$tmp/done"
    elif contained "$ref" "$base"; then
        echo "$name: every commit is on $base (or it has none of its own yet) -> no command here, a person decides"
        echo "$name" >>"$tmp/done"
    else
        echo "$name $sha $ref" >>"$tmp/open"
    fi
done <"$tmp/branches"
: >"$tmp/in"
while read -r name sha ref; do
    while read -r other _ oref; do
        [ "${other#origin/}" != "${name#origin/}" ] || continue
        contained "$ref" "$oref" || continue
        # Two branches that hold the same: only the later name is listed, so one stays.
        ! contained "$oref" "$ref" || [[ $name > $other ]] || continue
        echo "$name $other" >>"$tmp/in"
    done <"$tmp/open"
done <"$tmp/open"
# Name a holder that is not itself contained, so that the branch to keep is the one shown.
awk 'NR==FNR{inside[$1]=1; next} !($1 in first){order[++n]=$1; first[$1]=$2} !($1 in top) && !($2 in inside){top[$1]=$2}
    END{for(i=1;i<=n;i++){b=order[i]; print b, (b in top ? top[b] : first[b])}}' "$tmp/in" "$tmp/in" |
    while read -r name other; do
        echo "$name: contained in $other -> no command here, a person decides"
        echo "$name" >>"$tmp/done"
    done

echo "== worktrees"
git worktree list --porcelain | awk '/^worktree /{w=substr($0,10); print w > "/dev/stderr"} /^branch /{sub("refs/heads/","",$2); print w "\t" $2} /^detached/{print w "\t(detached)"}' 2>"$tmp/trees" >"$tmp/wt"
while IFS=$'\t' read -r wt branch; do
    dirty=$(git --no-optional-locks -C "$wt" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
    finished=''
    grep -qxF -- "$branch" "$tmp/done" && finished=1
    [ -n "$finished" ] || [ "$dirty" != 0 ] || continue
    line="$wt ($branch): $dirty uncommitted"
    if [ -z "$finished" ]; then
        echo "$line -> no command, the work is in progress or forgotten"
    else
        # As tools/post_merge_cleanup.sh splits them: files a run makes again, and files that stop it.
        own=''
        [ ! -d "$wt/local" ] || own=$(cd "$wt" && find local -type f ! -name .DS_Store)
        again=$(grep -cE '^local/(replay|stitch|notices-sv)/' <<<"$own")
        other=$(grep -vE '^local/(replay|stitch|notices-sv)/' <<<"$own" | grep -c .)
        [ "$again$other" = 00 ] || line="$line, $again files in local/replay, local/stitch and local/notices-sv, $other elsewhere under local/"
        how="git worktree remove $wt"
        [ "$other" = 0 ] || how="move the $other first (the cleanup refuses, and git would delete them), then $how"
        echo "$line, branch listed above -> $how"
    fi
done <"$tmp/wt"

echo "== commits only on test/* branches"
tests=$(git for-each-ref --format='%(refname)' 'refs/heads/test' 'refs/remotes/origin/test')
if [ -n "$tests" ]; then
    others=$(git for-each-ref --format='%(refname)' refs/heads refs/remotes/origin | grep -vE '^refs/(heads|remotes/origin)/test/')
    # By patch too: a commit picked onto a test branch is not only there.
    # shellcheck disable=SC2086
    git log -p --no-merges $others | git patch-id --stable | awk '{print $1}' >"$tmp/ids"
    # shellcheck disable=SC2086
    git log -p --no-merges $tests --not $others | git patch-id --stable |
        awk 'NR==FNR{seen[$1]=1; next} !($1 in seen){print $2}' "$tmp/ids" - |
        while read -r c; do git log -1 --format='%h %s -> no command, move it to a branch of its own to keep it' "$c"; done
fi

echo "== open coms channels"
if command -v coms >/dev/null; then
    coms list orna-goggles | awk '$2=="open"{print $1}' | while read -r id; do
        IFS=$'\t' read -r at who _ < <(coms last "$id")
        echo "$id: last $who $at -> coms close $id && coms archive $id"
    done
else
    echo "coms is not on PATH"
fi

echo "== processes over an hour old with their folder in a worktree (nothing is stopped)"
lsof -a -d cwd -F pn 2>/dev/null | awk '/^p/{p=substr($0,2)} /^n/{print p "\t" substr($0,2)}' |
    while IFS=$'\t' read -r pid cwd; do
        while IFS= read -r wt; do
            case $cwd/ in "$wt"/*) ;; *) continue ;; esac
            read -r age cmd < <(ps -o etime=,command= -p "$pid")
            # etime is [[days-]hours:]minutes:seconds.
            case $age in *-* | *:*:*) echo "pid $pid, $age, in $cwd: ${cmd:0:120}" ;; esac
            break
        done <"$tmp/trees"
    done
exit $rc
