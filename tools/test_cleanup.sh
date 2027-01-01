#!/bin/bash
# tools/post_merge_cleanup.sh and tools/cleanup_sweep.sh against a throwaway repository, with a fake gh, coms, lsof and ps: tools/test_cleanup.sh
# The checks are quoted for eval, which shellcheck cannot see into.
# shellcheck disable=SC2016,SC2034
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -u
tools=$(cd "$(dirname "$0")" && pwd)
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export CLEANUP_URL_RE='/origin\.git$' LOG="$tmp/log"

mkdir "$tmp/bin"
# pr view answers from STUB_*; pr list answers the stacked PRs (--base) or the merged ones.
cat >"$tmp/bin/gh" <<'STUB'
#!/bin/sh
case "$1 $2 $*" in
    "pr view "*closingIssuesReferences*) printf '%s\n' "${STUB_TEXT:-}"; for i in ${STUB_ISSUES:-}; do echo "$i"; done ;;
    "pr view "*) echo "${STUB_STATE:-MERGED} ${STUB_BRANCH:-feat/x} ${STUB_HEAD} dev ${STUB_CROSS:-false}" ;;
    "pr list "*--base*) [ -z "${STUB_STACKED_FAIL:-}" ] || exit 1; for n in ${STUB_STACKED:-}; do echo "$n"; done ;;
    "pr list "*) [ -z "${STUB_MERGED:-}" ] || printf '%s\n' "$STUB_MERGED" ;;
    "issue view "*) echo "${STUB_ISSUE_STATE:-CLOSED}" ;;
    *) exit 1 ;;
esac
STUB
cat >"$tmp/bin/coms" <<'STUB'
#!/bin/sh
case "$1" in
    show) case " ${STUB_CHANNELS:-} " in *" $2 "*) exit 0 ;; *) exit 1 ;; esac ;;
    close | archive) echo "$1 $2" >>"$LOG" ;;
    list) echo "CHANNEL  STATE  LAST  NEXT-TURN"; for c in ${STUB_CHANNELS:-}; do echo "$c  open  x  worker"; done ;;
    last) printf '2026-01-02T03:04Z\tleader\t3\n' ;;
esac
STUB
# STUB_PROCS: "pid:etime:cwd" words.
cat >"$tmp/bin/lsof" <<'STUB'
#!/bin/sh
for p in ${STUB_PROCS:-}; do printf 'p%s\nfcwd\nn%s\n' "${p%%:*}" "${p##*:}"; done
STUB
cat >"$tmp/bin/ps" <<'STUB'
#!/bin/sh
for a; do pid=$a; done
for p in ${STUB_PROCS:-}; do [ "${p%%:*}" != "$pid" ] || { e=${p#*:}; e=${e%:*}; echo "$(echo "$e" | tr . :) sleep $pid"; }; done
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

pass=0 failed=0
check() { # name, command...
    name=$1
    shift
    if "$@"; then pass=$((pass + 1)) && echo "ok: $name"; else failed=$((failed + 1)) && printf 'FAIL: %s (rc %s)\n%s\n' "$name" "$code" "$out"; fi
}
has() { case $out in *"$1"*) return 0 ;; esac; return 1; }
local_has() { git -C "$main" show-ref --verify --quiet "refs/heads/$1"; }
remote_has() { [ -n "$(git -C "$main" ls-remote --heads origin "refs/heads/$1")" ]; }
gone() { ! local_has feat/x && ! remote_has feat/x; }
kept() { local_has feat/x && remote_has feat/x; }

# A remote with dev and feat/x, a checkout of it on dev, the PR's squash merge on the remote's dev.
setup() {
    cd "$tmp" && rm -rf "$tmp/origin.git" "$tmp/repo" "$tmp/repo-worktrees"
    : >"$LOG"
    main=$tmp/repo wt=$tmp/repo-worktrees/x
    git init -q --bare -b dev "$tmp/origin.git"
    git init -q -b dev "$main"
    cd "$main" || exit 1
    mkdir tools
    cp "$tools/post_merge_cleanup.sh" "$tools/cleanup_sweep.sh" "$tools/usage.sh" tools/
    printf 'local/\nbuild/\n' >.gitignore
    git add -A && git commit -qm "chore(test): start"
    git remote add origin "$tmp/origin.git"
    git push -q origin dev
    git checkout -q -b feat/x
    echo x >x && git add x && git commit -qm "feat(x): x"
    git push -q origin feat/x
    STUB_HEAD=$(git rev-parse HEAD)
    export STUB_HEAD
    git checkout -q dev
    git merge -q --squash feat/x >/dev/null && git commit -qm "feat(x): x (#1)"
    git push -q origin dev
    git reset -q --hard HEAD~1
}
tree() { git -C "$main" worktree add -q "$wt" feat/x; }
run() { out=$("$main/tools/post_merge_cleanup.sh" "$@" 2>&1); code=$?; }

setup
STUB_STATE=OPEN run 1
check "PR not merged: refused" eval '[ $code = 1 ] && kept && has "not MERGED"'
run abc
check "not a number: refused" eval '[ $code = 1 ] && kept'
run 1 --channel ../x
check "channel id with dots: refused" eval '[ $code = 1 ] && kept'

setup && tree
mkdir -p "$wt/build" && echo b >"$wt/build/out" && mkdir "$wt/local" && ln -s "$main/x" "$wt/local/link"
STUB_CHANNELS="orna-goggles/x extra/one" run 1 --channel extra/one --channel orna-goggles/x
check "merged PR: worktree, branches, channels, dev" eval '[ $code = 0 ] && [ ! -d "$wt" ] && gone && [ "$(git -C "$main" rev-parse dev)" = "$(git -C "$main" rev-parse origin/dev)" ] && [ "$(sort "$LOG" | tr "\n" ,)" = "archive extra/one,archive orna-goggles/x,close extra/one,close orna-goggles/x," ]'

setup && tree
STUB_CHANNELS=orna-goggles/x run 1
check "channel with the branch's name, not asked for: named, left open, exit 0" eval '[ $code = 0 ] && gone && [ ! -s "$LOG" ] && has "channel orna-goggles/x: open, left as it is"'

setup
run 1 --channel extra/none
check "missing channel: nothing touched, exit 0" eval '[ $code = 0 ] && gone && [ ! -s "$LOG" ] && has "channel extra/none: none"'

setup && tree
git -C "$wt" commit -q --allow-empty -m "fix(x): more"
STUB_CHANNELS=orna-goggles/x run 1
check "tip moved past the head: branch, worktree, channel kept" eval '[ $code = 3 ] && local_has feat/x && ! remote_has feat/x && [ -d "$wt" ] && [ ! -s "$LOG" ] && has "not the PR head"'

setup
git -C "$main" push -q origin "$(git -C "$main" commit-tree -p "$STUB_HEAD" -m "chore(x): y" "$STUB_HEAD^{tree}"):refs/heads/feat/x"
run 1
check "remote moved past the head: remote kept" eval '[ $code = 3 ] && remote_has feat/x && ! local_has feat/x'

setup && tree
echo u >"$wt/untracked"
STUB_CHANNELS=orna-goggles/x run 1
check "uncommitted file: worktree and branch kept, file named" eval '[ $code = 3 ] && local_has feat/x && [ -f "$wt/untracked" ] && has "?? untracked" && [ ! -s "$LOG" ]'

setup && tree
mkdir -p "$wt/local/scratch" && echo s >"$wt/local/scratch/log"
run 1
check "own file under local/: worktree kept, file named" eval '[ $code = 3 ] && local_has feat/x && [ -f "$wt/local/scratch/log" ] && has "local/scratch/log"'

setup && tree
mkdir -p "$wt/local/replay" && echo a >"$wt/local/replay/a" && echo b >"$wt/local/replay/b"
run 1
check "only local/replay: removed, count said" eval '[ $code = 0 ] && [ ! -d "$wt" ] && gone && has "2 files in local/replay went with it"'

setup && tree
mkdir -p "$wt/local/notices-sv/Sources" && echo s >"$wt/local/notices-sv/Sources/main.swift"
run 1
check "only local/notices-sv: removed, count said" eval '[ $code = 0 ] && [ ! -d "$wt" ] && gone && has "1 files in local/notices-sv went with it"'

setup && tree
mkdir -p "$wt/local/notices-sv" "$wt/local/war" && echo p >"$wt/local/notices-sv/Package.swift" && echo w >"$wt/local/war/mine"
run 1
check "local/notices-sv and a file under local/war: refused, named" eval '[ $code = 3 ] && [ -f "$wt/local/war/mine" ] && has "local/war/mine" && ! has "local/notices-sv/Package.swift"'

setup && tree
mkdir -p "$wt/local/replay" "$wt/local/war" && echo a >"$wt/local/replay/a" && echo w >"$wt/local/war/mine"
run 1
check "local/replay and a file under local/war: refused, named" eval '[ $code = 3 ] && local_has feat/x && [ -f "$wt/local/replay/a" ] && [ -f "$wt/local/war/mine" ] && has "local/war/mine" && ! has "local/replay/a"'

setup && tree
mkdir -p "$main/local/replay" "$main/local/war" "$wt/local" && echo keep >"$main/local/replay/a" && echo keep >"$main/local/war/w"
ln -s "$main/local/replay" "$wt/local/replay" && ln -s "$main/local/war" "$wt/local/war"
run 1
check "links into the main checkout: not followed, its files stay" eval '[ $code = 0 ] && [ ! -d "$wt" ] && [ -f "$main/local/replay/a" ] && [ -f "$main/local/war/w" ] && ! has "went with it"'

setup && tree
mkdir -p "$wt/local/stitch/deep/er" && echo s >"$wt/local/stitch/deep/er/f"
run 1
check "nested file in local/stitch: removed, count said" eval '[ $code = 0 ] && [ ! -d "$wt" ] && has "1 files in local/stitch went with it"'

setup && tree
mkdir -p "$wt/local" && echo r >"$wt/local/replay"
run 1
check "a file that is only named local/replay: refused" eval '[ $code = 3 ] && [ -f "$wt/local/replay" ]'

setup
STUB_STACKED="7 8" run 1
check "stacked open PR: remote kept and PRs listed" eval '[ $code = 3 ] && remote_has feat/x && ! local_has feat/x && has "#7" && has "#8"'
setup
STUB_STACKED_FAIL=1 run 1
check "stacked list unreadable: remote kept" eval '[ $code = 3 ] && remote_has feat/x'

setup && tree
cd "$wt" || exit 1
out=$(tools/post_merge_cleanup.sh 1 2>&1)
code=$?
cd "$tmp" || exit 1
check "called from inside the worktree" eval '[ $code = 0 ] && [ ! -d "$wt" ] && gone'

setup
echo dirty >>"$main/.gitignore"
run 1
check "main checkout dirty: dev not updated" eval '[ $code = 3 ] && gone && [ "$(git -C "$main" rev-parse dev)" != "$(git -C "$main" rev-parse origin/dev)" ] && has "uncommitted changes"'
setup
git -C "$main" checkout -q -b other
run 1
check "main checkout on another branch: said" eval '[ $code = 3 ] && has "not on dev"'
setup
git -C "$main" checkout -q feat/x
run 1
check "branch checked out in the main checkout: kept" eval '[ $code = 3 ] && local_has feat/x && has "main checkout"'

setup
git -C "$main" push -q origin :feat/x
run 1
check "branch only local" eval '[ $code = 0 ] && gone'
setup
git -C "$main" update-ref -d refs/heads/feat/x
run 1
check "branch only remote" eval '[ $code = 0 ] && gone'

setup
STUB_CROSS=true run 1
check "fork: remote not touched" eval '[ $code = 0 ] && remote_has feat/x'
setup
STUB_BRANCH=dev STUB_HEAD=$(git -C "$main" rev-parse dev) run 1
check "dev as head: never deleted" eval '[ $code = 3 ] && local_has dev && remote_has dev'
setup
STUB_ISSUES=5 STUB_ISSUE_STATE=OPEN run 1
check "linked issue still open: reported" eval '[ $code = 3 ] && has "issue #5 is OPEN" && gone'
setup
STUB_TEXT="Fixes #6, refs #9" STUB_ISSUE_STATE=OPEN run 1
check "issue closed by the text only: reported" eval '[ $code = 3 ] && has "issue #6 is OPEN" && ! has "#9"'
setup
git -C "$main" remote set-url --push origin "$tmp/elsewhere.git"
run 1
check "push URL elsewhere: refused" eval '[ $code = 1 ] && kept'

# The sweep: one repository holding each group.
setup && tree
git -C "$main" fetch -q && git -C "$main" reset -q --hard origin/dev
git -C "$main" checkout -q -b part dev && echo a >"$main/a" && git -C "$main" add a && git -C "$main" commit -qm "feat(a): a"
git -C "$main" checkout -q -b big part && echo b >"$main/b" && git -C "$main" add b && git -C "$main" commit -qm "feat(b): b"
git -C "$main" checkout -q -b picked dev && echo p >"$main/p" && git -C "$main" add p && git -C "$main" commit -qm "feat(p): p"
git -C "$main" checkout -q dev && echo d >"$main/d" && git -C "$main" add d && git -C "$main" commit -qm "chore(d): d"
git -C "$main" cherry-pick picked >/dev/null && git -C "$main" push -q origin dev
git -C "$main" checkout -q -b test/one dev && echo t >"$main/t" && git -C "$main" add t && git -C "$main" commit -qm "test(only): here" && git -C "$main" checkout -q dev
echo u >"$wt/untracked"
mkdir -p "$wt/local/replay" && echo o >"$wt/local/own" && echo r >"$wt/local/replay/r"
before=$(git -C "$main" for-each-ref; git -C "$main" worktree list)
out=$(STUB_MERGED="1 $STUB_HEAD" STUB_CHANNELS=orna-goggles/x STUB_PROCS="111:02.00.00:$wt 222:59.00:$wt 333:1-00.00.00:/elsewhere" "$main/tools/cleanup_sweep.sh" 2>&1)
code=$?
check "sweep: merged head, with the command" has "feat/x: head of merged PR #1 -> tools/post_merge_cleanup.sh 1"
check "sweep: contained in another branch" has "part: contained in big"
check "sweep: all on the base by patch" has "picked: every commit is on origin/dev"
check "sweep: container is not listed" eval '! has "big: "'
check "sweep: worktree of such a branch and its dirt" eval 'has "$wt (feat/x): 1 uncommitted, 1 files in local/replay, local/stitch and local/notices-sv, 1 elsewhere" && has "move the 1 first" && has "git worktree remove $wt"'
check "sweep: test-only commit" has "test(only): here"
check "sweep: open channel, last author" has "orna-goggles/x: last leader 2026-01-02T03:04Z"
check "sweep: old process only" eval 'has "pid 111" && ! has "pid 222" && ! has "pid 333"'
check "sweep: removes nothing" eval '[ $code = 0 ] && [ "$before" = "$(git -C "$main" for-each-ref; git -C "$main" worktree list)" ] && [ ! -s "$LOG" ] && [ -f "$wt/untracked" ]'

echo
echo "PASS: $pass FAIL: $failed"
[ "$failed" = 0 ]
