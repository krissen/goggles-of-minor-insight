#!/bin/bash
# Clean up after a merged pull request: tools/post_merge_cleanup.sh <PR> [--channel <id> ...]
# Removes the branch's worktree, deletes the branch here and on origin, closes and archives the coms channels named with --channel and fast-forwards the base branch.
# A branch is deleted only when GitHub says the PR is MERGED and the branch's tip is exactly the PR's head commit: a squash merge leaves the commits off the base, so `git branch -d` refuses, and -D would also delete work that was never pushed.
# No other channel is closed: one with the branch's name may be in use for other work, so it is only named.
# Never --force, never stash. Exit 0 all done, 1 refused, 3 done except what is listed with "left:".
# The rules follow the post-merge script of the maintainer's other project. Tested by tools/test_cleanup.sh.
set -euo pipefail

repo=krissen/goggles-of-minor-insight
# The only folders under local/ whose files may go with a worktree: a run of the replay, of the stitching or of check_notices_sv.py makes them again.
# Everything else there may be the only copy. tools/cleanup_sweep.sh has the same three.
regenerable=(local/replay local/stitch local/notices-sv)
die() { echo "post_merge_cleanup: $*" >&2; exit 1; }
left=0
keep() { echo "  left: $*"; left=1; }
usage="usage: tools/post_merge_cleanup.sh <PR> [--channel <id> ...]"

pr='' channels=''
while [ $# -gt 0 ]; do
    case $1 in
        -h | --help) printf '%s\n' "$usage" "Only the coms channels named with --channel are closed."; exit 0 ;;
        --channel)
            [ $# -ge 2 ] || die "$usage"
            [[ $2 =~ ^[A-Za-z0-9_-][A-Za-z0-9_.-]*(/[A-Za-z0-9_-][A-Za-z0-9_.-]*)+$ ]] || die "not a channel id: $2"
            channels="$channels $2"
            shift
            ;;
        -*) echo "post_merge_cleanup: unknown option $1; $usage" >&2; exit 2 ;;
        *) [ -z "$pr" ] || die "$usage"; pr=$1 ;;
    esac
    shift
done
[[ $pr =~ ^[0-9]+$ ]] || die "$usage"

common=$(git rev-parse --path-format=absolute --git-common-dir) || die "not in a git checkout"
main=$(dirname "$common")
# From here on the main checkout: the caller's folder may be the worktree that is removed.
cd "$main"

unset GITHUB_TOKEN
info=$(gh pr view "$pr" -R "$repo" --json state,headRefName,headRefOid,baseRefName,isCrossRepository \
    -q '[.state, .headRefName, .headRefOid, .baseRefName, (.isCrossRepository | tostring)] | join(" ")') || die "could not read PR #$pr"
read -r state branch head base cross <<<"$info"
[ -n "${cross:-}" ] || die "could not read PR #$pr"
[ "$state" = MERGED ] || die "PR #$pr is $state, not MERGED; nothing is removed"

# A delete goes to every push URL, so there must be one, and it and the fetch URL must be this repository.
url_re=${CLEANUP_URL_RE:-'^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)krissen/goggles-of-minor-insight(\.git)?/?$'}
urls=$(git remote get-url --all origin && git remote get-url --push --all origin) || die "no remote origin"
[ "$(git remote get-url --push --all origin | wc -l)" -eq 1 ] || die "origin has more than one push URL"
while IFS= read -r u; do
    [[ $u =~ $url_re ]] || die "origin is not github.com/$repo: $u"
done <<<"$urls"
echo "PR #$pr: MERGED, branch $branch (head ${head:0:9}) into $base"

# GitHub links closing words only for a PR into the default branch, so the text is read too.
text=$(gh pr view "$pr" -R "$repo" --json title,body,closingIssuesReferences \
    -q '.title, .body, .closingIssuesReferences[].number') || die "could not read the text of PR #$pr"
issues=$({
    grep -E '^[0-9]+$' <<<"$text" || true
    grep -oiE "\b(close[sd]?|fix(es|ed)?|resolve[sd]?):? +($repo)?#[0-9]+" <<<"$text" | grep -oE '[0-9]+$' || true
} | sort -un)
for n in $issues; do
    s=$(gh issue view "$n" -R "$repo" --json state -q .state) || die "could not read issue #$n"
    [ "$s" = CLOSED ] || keep "issue #$n is $s, though the PR closes it"
done

worktree_of() {
    git worktree list --porcelain | awk -v b="branch refs/heads/$1" '/^worktree /{w=substr($0,10)} $0==b && !f{print w; f=1}'
}

mine=1
case $branch in
    dev | main | master | "$base") mine=0; keep "$branch is a branch others build on; not removed" ;;
esac

# done_with: the work is finished here.
done_with=$mine
slug=${branch##*/}
if [ "$mine" = 1 ]; then
    tip=$(git rev-parse -q --verify "refs/heads/$branch" || true)
    if [ -z "$tip" ]; then
        echo "  local branch $branch: none"
    elif [ "$tip" != "$head" ]; then
        keep "local branch $branch is at ${tip:0:9}, not the PR head ${head:0:9}: it may hold unpushed work"
        done_with=0
    else
        wt=$(worktree_of "$branch")
        if [ -n "$wt" ]; then
            slug=${wt##*/}
            # git removes ignored files without a word; a worktree's own files under local/ are real files, the shared ones links.
            # -type f and no -L: a link into the main checkout is not followed, and removal takes the link alone.
            own=''
            [ ! -d "$wt/local" ] || own=$(cd "$wt" && find local -type f ! -name .DS_Store)
            other=$(grep -vE "^($(IFS='|'; echo "${regenerable[*]}"))/" <<<"$own" || true)
            if [ "$wt" -ef "$main" ]; then
                keep "$branch is checked out in the main checkout $main; switch it to $base and run again"
                done_with=0
            elif [ -n "$other" ]; then
                keep "worktree $wt and branch $branch: files of its own under local/ would be lost; move or delete them and run again:"
                head -5 <<<"$other" | /usr/bin/sed 's/^/      /'
                echo "      ($(wc -l <<<"$other" | tr -d ' ') in all)"
                done_with=0
            elif err=$(git worktree remove "$wt" 2>&1); then
                echo "  worktree $wt: removed"
                for dir in "${regenerable[@]}"; do
                    n=$(grep -c "^$dir/" <<<"$own" || true)
                    [ "$n" = 0 ] || echo "    $n files in $dir went with it"
                done
            else
                keep "worktree $wt and branch $branch: git refused (${err//$'\n'/ })"
                git -C "$wt" status --porcelain | /usr/bin/sed 's/^/      /'
                done_with=0
            fi
        fi
        if [ "$done_with" = 1 ]; then
            # Deletes only if the ref still points at the PR head.
            if git update-ref -d "refs/heads/$branch" "$head"; then
                echo "  local branch $branch: deleted"
            else
                keep "local branch $branch moved during cleanup; not deleted"
            fi
        fi
    fi

    if [ "$cross" = true ]; then
        echo "  remote branch: on a fork, not touched"
    else
        rtip=$(git ls-remote --heads origin "refs/heads/$branch" | awk '{print $1}')
        if [ -z "$rtip" ]; then
            echo "  remote branch origin/$branch: none"
        elif [ "$rtip" != "$head" ]; then
            keep "remote branch origin/$branch is at ${rtip:0:9}, not the PR head ${head:0:9}"
        elif ! stacked=$(gh pr list -R "$repo" --base "$branch" --state open --limit 100 --json number -q '.[].number'); then
            keep "remote branch origin/$branch kept: could not read the open PRs based on it"
        elif [ -n "$stacked" ]; then
            # shellcheck disable=SC2086  # one number per word
            keep "remote branch origin/$branch kept: GitHub would close the open PRs based on it:$(printf ' #%s' $stacked)"
        # The lease makes the delete fail if the branch moved after ls-remote.
        elif git push -q --force-with-lease="refs/heads/$branch:$head" origin ":refs/heads/$branch"; then
            echo "  remote branch origin/$branch: deleted"
        else
            keep "remote branch origin/$branch: not deleted"
        fi
    fi
fi

git fetch -q --prune origin || keep "could not fetch origin"
if [ "$(git branch --show-current)" != "$base" ]; then
    keep "the main checkout $main is not on $base; $base not updated"
elif [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    keep "the main checkout $main has uncommitted changes; $base not updated"
elif git merge -q --ff-only "origin/$base"; then
    echo "  $base: at $(git rev-parse --short HEAD)"
else
    keep "$base in $main cannot fast-forward to origin/$base"
fi

own_id=orna-goggles/$slug
if [ "$done_with" = 1 ] && [[ " $channels " != *" $own_id "* ]] && command -v coms >/dev/null &&
    [ -n "$(coms list orna-goggles | awk -v id="$own_id" '$1 == id && $2 == "open"')" ]; then
    echo "  channel $own_id: open, left as it is (--channel $own_id closes it)"
fi
if [ -n "$channels" ] && ! command -v coms >/dev/null; then
    keep "coms is not on PATH; channels left open: $channels"
    channels=''
fi
for id in $channels; do
    if ! coms show "$id" --seq >/dev/null 2>&1; then
        echo "  channel $id: none"
    elif coms close "$id" >/dev/null && coms archive "$id" >/dev/null; then
        echo "  channel $id: closed and archived"
    else
        keep "channel $id: not closed and archived"
    fi
done

[ "$left" = 0 ] || exit 3
