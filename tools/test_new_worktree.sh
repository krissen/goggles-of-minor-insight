#!/bin/sh
# tools/new_worktree.sh against a throwaway repository: tools/test_new_worktree.sh
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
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

# A new worktree takes exactly one of --issue and --no-issue, and says so before anything is made.
for args in "" "--issue 3 --no-issue" "--issue" "--issue 0" "--issue x" "--issue -1"; do
    # shellcheck disable=SC2086  # split on purpose
    run one $args
    [ "$code" != 0 ] && [ ! -e "$tree" ] && ! git show-ref --verify --quiet refs/heads/feat/one || fail "made or passed with: $args"
    [ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ] || fail "not one line for: $args"
done

run one --issue 12
[ "$code" = 0 ] || fail "new worktree"
[ "$(git config branch.feat/one.issue)" = 12 ] || fail "the issue is not saved"
[ "$(git -C "$tree" branch --show-current)" = feat/one ] || fail "branch"
for p in $items local/war local/diag-a local/yaco-1; do linked "$tree" "$p"; done
[ ! -L "$tree/local" ] || fail "local/ itself must be the worktree's own"
case $out in *"skipped: Tests/"*) ;; *) fail "a missing file is not said" ;; esac

run one --no-issue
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

# The main checkout's own entry is a link to elsewhere, and local/ is linked whole: nothing in it may be replaced.
mkdir "$tmp/capture"
echo seen >"$tmp/capture/log.txt"
ln -s "$tmp/capture" "$main/local/recording-one"
run one --relink
[ "$code" = 0 ] && [ "$(readlink "$main/local/recording-one")" = "$tmp/capture" ] && [ -f "$main/local/recording-one/log.txt" ] ||
    fail "a link of the main checkout was replaced through a linked folder"

# The worktree folder itself being the main checkout under another name changes nothing either.
ln -s "$main" "$main-worktrees/alias"
run alias --relink
[ "$(readlink "$main/local/recording-one")" = "$tmp/capture" ] && [ ! -L "$main/$items" ] && [ ! -L "$main/local/war" ] || fail "an alias of the main checkout was relinked"
rm "$main-worktrees/alias"

# A link that names the same entry of the main checkout in another spelling is kept; one that goes around it is replaced.
rm "$tree/local"
mkdir "$tree/local"
ln -s ../../../repo/local/war "$tree/local/war"
ln -s "$tmp/capture" "$tree/local/recording-one"
ln -s "$main" "$tmp/other-name"
ln -s "$tmp/other-name/local/diag-a" "$tree/local/diag-a"
run one --relink
[ "$code" = 0 ] && [ "$(readlink "$tree/local/war")" = ../../../repo/local/war ] && [ "$(readlink "$tree/local/diag-a")" = "$tmp/other-name/local/diag-a" ] ||
    fail "a link to the same entry was replaced"
linked "$tree" local/recording-one

# The main checkout's entry points into the worktree: what it points at is the only copy.
mv "$main/local/assess.ts" "$tree/local/assess.ts.kept"
rm -f "$tree/local/assess.ts"
mv "$tree/local/assess.ts.kept" "$tree/local/assess.ts"
ln -s "$tree/local/assess.ts" "$main/local/assess.ts"
run one --relink
[ ! -L "$tree/local/assess.ts" ] && [ "$(cat "$main/local/assess.ts")" = ts ] || fail "the only copy was removed"
rm "$main/local/assess.ts"
echo ts >"$main/local/assess.ts"

run none --relink
[ "$code" != 0 ] || fail "relink of no worktree"
git -C "$main" branch other
run two --branch other --issue 7
[ "$code" = 0 ] && [ "$(git -C "$main-worktrees/two" branch --show-current)" = other ] || fail "existing branch"
[ "$(git config branch.other.issue)" = 7 ] || fail "the issue of an existing branch is not saved"
git worktree remove --force "$main-worktrees/two"
run two --branch other --no-issue
[ "$code" = 0 ] && [ "$(git config branch.other.issue)" = 7 ] || fail "--no-issue changed a saved number"
run two --relink --issue 8
[ "$code" != 0 ] && [ "$(git config branch.other.issue)" = 7 ] || fail "--relink took --issue"

# Every writer, in a worktree with links (refuses, main unchanged) and in the main checkout (writes as before).
tools=$(dirname "$script")
cp -R "$tools" "$main/tools"
cp -R "$tools/../App" "$tools/../Shared" "$tools/../Keyboard" "$main/"
cp "$tools"/../Sources/GogglesCore/{Typing,TouchModel,KeyboardText}.swift Sources/GogglesCore/
rm -rf "$main/tools/__pycache__"
mkdir -p local/builds local/wishlists local/yaco-1 Tests/GogglesCoreTests/Fixtures
echo ts >local/assess.ts
echo table >Tests/GogglesCoreTests/Fixtures/yaco_reference.json
echo '{"last_updated": "x"}' >local/yaco-1/manifest.json
cp local/yaco-1/manifest.json local/yaco-1/extra.json
echo '{"entries": []}' >local/yaco-1/codex.0.json
cp local/yaco-1/codex.0.json local/yaco-1/en.0.json
echo '{}' >local/yaco-1/boss.json
echo '{"items": []}' >local/catalog.json
python3 -I - local/builds/a.xlsx <<'PY'
import sys, zipfile
ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("xl/workbook.xml", f'<workbook {ns} xmlns:r="{rel}"><sheets><sheet name="S" sheetId="1" r:id="a"/></sheets></workbook>')
    z.writestr("xl/_rels/workbook.xml.rels", f'<Relationships><Relationship Id="a" Type="{rel}/worksheet" Target="worksheets/s.xml"/></Relationships>')
    z.writestr("xl/worksheets/s.xml", f'<worksheet {ns}><sheetData/></worksheet>')
PY
git add tools App Shared Keyboard Sources && git commit -qm "chore(test): tools"
run writers --branch writers --no-issue
! git config branch.writers.issue >/dev/null || fail "--no-issue saved a number"
[ "$code" = 0 ] || fail "worktree for the writers"
work=$main-worktrees/writers
snapshot() { (cd "$main" && find local Sources Tests -type f | sort | tr '\n' '\0' | xargs -0 shasum); }
before=$(snapshot)

refuses() {
    code=0
    out=$(cd "$work" && "$@" 2>&1) || code=$?
    [ "$code" != 0 ] || fail "did not refuse: $*"
    case $out in *"run this in $main"*) ;; *) fail "another error than the guard's: $*" ;; esac
    [ "$(snapshot)" = "$before" ] || fail "the main checkout changed: $*"
}
refuses python3 -I tools/import_yaco.py local/yaco-1
refuses python3 -I tools/import_yaco.py local/yaco-1 --dropped local/war/dropped.json
refuses python3 -I tools/wishlist_draft.py local/catalog.json local/builds/a.xlsx --sheet S -o local/wishlists
refuses python3 -I tools/wishlist_draft.py local/catalog.json local/builds/a.xlsx --sheet S -o local/own --overview local/wishlists/overview.md
refuses python3 -I tools/make_icon.py local/war/icon.png
refuses tools/yaco_reference.mjs local/assess.ts
refuses tools/fetch_build_sheets.sh
refuses tools/preview_pages.sh local/war/preview
refuses tools/icon_probe.sh device team local/war/shot.png
refuses tools/build_info.sh local/war/build.txt
refuses python3 -I tools/raid_fixtures.py local/war local/war/0634.tsv
refuses swift tools/stitch_war.swift local/war local/war/stitched
# A path through a link from a folder inside it, and the main checkout's own tool run on a worktree's path.
refuses sh -c 'cd local/war && ../../tools/guard_write.sh new.txt'
refuses "$main/tools/guard_write.sh" local/war/new.txt
[ ! -e "$work/local/own" ] || fail "something was written before the refusal"
(cd "$work" && tools/guard_write.sh local/own/new.txt build/x "$tmp/elsewhere" >/dev/null) || fail "the worktree's own paths are refused"

# An entry of the main checkout that is itself a link to elsewhere: a write through it is still a write to it.
mkdir "$tmp/shared"
ln -s "$tmp/shared" "$main/local/screens-x"
ln -s "$main/local/screens-x" "$work/local/screens-x"
before=$(snapshot)
refuses tools/build_info.sh local/screens-x/result.txt
[ ! -e "$tmp/shared/result.txt" ] || fail "written through the main checkout's link"
mkdir "$main/local/assess"
ln -s "$main/local/assess" "$work/local/assess"
before=$(snapshot)
refuses python3 -I tools/measure_assess.py local/war
rm "$work/local/assess"
rmdir "$main/local/assess"
before=$(snapshot)
ln -s local/screens-x "$work/hop"
refuses tools/guard_write.sh hop/result.txt
(cd "$main" && tools/guard_write.sh local/screens-x/result.txt >/dev/null) || fail "the main checkout's own link is refused there"

# The path that was checked is the path that is written: every writer called from a subfolder, on a relative path.
from_tools() { (cd "$work/tools" && "$@"); }
refuses from_tools python3 -I import_yaco.py ../local/yaco-1 -o ../local/war/items.json
refuses from_tools python3 -I import_yaco.py ../local/yaco-1 --dropped ../local/war/dropped.json
refuses from_tools python3 -I wishlist_draft.py ../local/catalog.json ../local/builds/a.xlsx --sheet S -o ../local/wishlists
refuses from_tools python3 -I make_icon.py ../local/war/icon.png
refuses from_tools ./yaco_reference.mjs ../local/assess.ts ../local/war/table.json
refuses from_tools ./fetch_build_sheets.sh
refuses from_tools ./preview_pages.sh ../local/war/preview
refuses from_tools ./icon_probe.sh device team ../local/war/shot.png
refuses from_tools ./build_info.sh ../local/war/build.txt
refuses from_tools swift stitch_war.swift ../local/war ../local/war/stitched

# A file that a writer names itself, inside an own folder, but that is a link into the main checkout.
mkdir -p "$work/local/own"
ln -s "$main/local/war/light.txt" "$work/local/own/icon-dark.png"
refuses python3 -I tools/make_icon.py local/own/icon.png
rm -r "$work/local/own"

# Phone, simulator and Xcode as stand-ins: icon_probe and preview_pages run whole, and write where the caller meant.
for name in xcodegen sleep; do printf '#!/bin/sh\n' >"$tmp/stubs-$name"; done
mkdir "$tmp/stubs"
mv "$tmp/stubs-xcodegen" "$tmp/stubs/xcodegen"
mv "$tmp/stubs-sleep" "$tmp/stubs/sleep"
printf '#!/bin/sh\necho "** BUILD SUCCEEDED **"\n' >"$tmp/stubs/xcodebuild"
cat >"$tmp/stubs/xcrun" <<'STUB'
#!/bin/sh
echo "App installed com.apple.CoreSimulator.SimRuntime.iOS-1"
file=''
while [ $# -gt 0 ]; do
    case $1 in
        --destination) file=$2 ;;
        screenshot) case ${2:-} in *.png) file=$2 ;; esac ;;
    esac
    shift
done
[ -z "$file" ] || { mkdir -p "$(dirname "$file")" && echo picture >"$file"; }
STUB
chmod +x "$tmp/stubs/"*
(cd "$work/tools" && PATH="$tmp/stubs:$PATH" ./icon_probe.sh device team local/war/shot.png >/dev/null 2>&1) || fail "icon_probe with stand-ins"
[ "$(snapshot)" = "$before" ] || fail "icon_probe wrote into the main checkout"
[ -s "$work/tools/local/war/shot.png" ] || fail "icon_probe did not write where the caller meant"
out=$(cd "$work/tools" && PATH="$tmp/stubs:$PATH" PREVIEW_LOCK="$tmp/preview.lock" PREVIEW_HEAVY_LOCK= PREVIEW_SWAP=100000000 PREVIEW_LOAD=100000 PREVIEW_STOP_LOAD=100000 ./preview_pages.sh local/war/preview 2>&1) || fail "preview_pages with stand-ins"
[ "$(snapshot)" = "$before" ] && [ -s "$work/tools/local/war/preview/game-war.png" ] || fail "preview_pages did not write where the caller meant"

works() {
    code=0
    out=$(cd "$main" && "$@" 2>&1) || code=$?
    [ "$code" = 0 ] || fail "failed in the main checkout: $*"
}
works python3 -I tools/import_yaco.py local/yaco-1
works python3 -I tools/import_yaco.py local/yaco-1 --dropped local/war/dropped.json
works python3 -I tools/wishlist_draft.py local/catalog.json local/builds/a.xlsx --sheet S -o local/wishlists --overview local/wishlists/overview.md
works python3 -I tools/make_icon.py local/war/icon.png
works tools/build_info.sh local/war/build.txt
mkdir "$tmp/bin"
# shellcheck disable=SC2016  # the stand-in expands them, not this script
printf '#!/bin/sh\nwhile [ "$1" != -o ]; do shift; done\necho sheet >"$2"\n' >"$tmp/bin/curl"
chmod +x "$tmp/bin/curl"
works env PATH="$tmp/bin:$PATH" tools/fetch_build_sheets.sh
[ -s local/builds/sheets/deity.xlsx ] && [ -s local/builds/sheets/celestial-augments.xlsx ] && [ -s local/war/icon.png ] && [ -s local/wishlists/overview.md ] || fail "a main run wrote nothing"
# These need a phone, a simulator, a recording or third-party source: the guard alone, on what they would write.
works tools/guard_write.sh Tests/GogglesCoreTests/Fixtures/yaco_reference.json local/war/preview local/war/shot.png local/war/stitched

echo "new_worktree: all tests passed"
