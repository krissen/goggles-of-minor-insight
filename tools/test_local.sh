#!/bin/sh
# The full suite on a machine that has the player's files: stops when the catalog or the reference table is missing, where
# swift test alone would skip those tests in silence, and ends with what was skipped and why.
# Usage: tools/test_local.sh [arguments to swift test]
set -eu
# Every other argument is swift test's, which refuses what it does not know.
case ${1:-} in -h | --help) /usr/bin/sed -n '/^# shellcheck/d; 2,/^[^#]/s/^# \{0,1\}//p' "$0"; exit 0 ;; esac
cd "$(dirname "$0")/.."
for file in Sources/GogglesCore/Resources/items.json Tests/GogglesCoreTests/Fixtures/yaco_reference.json; do
    [ -f "$file" ] || {
        echo "test_local: missing $file; run tools/new_worktree.sh $(basename "$PWD") --relink (main checkout: see docs/developer/building.md)" >&2
        exit 1
    }
done
log=$(mktemp)
trap 'rm -f "$log"' EXIT
code=0
swift test "$@" >"$log" 2>&1 || code=$?
cat "$log"
echo "test_local: $(grep -c 'Test skipped - no catalog' "$log" || true) tests skipped for a missing catalog; all skips by reason:"
/usr/bin/sed -n 's/^.*Test skipped - //p' "$log" | sort | uniq -c
exit "$code"
