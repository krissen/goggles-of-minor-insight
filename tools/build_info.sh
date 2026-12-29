#!/bin/sh
# Writes which build this is to the file given: tools/build_info.sh OUTPUT. The app's build runs it (project.yml).
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
root=$(cd "$(dirname "$0")/.." && pwd)
out=$("$root/tools/guard_write.sh" "$1") || exit 1
identity=unknown
# Only a repository of our own: git would otherwise answer for one that the folder happens to lie in.
if [ -e "$root/.git" ] && described=$(git -C "$root" describe --tags --always --dirty 2>/dev/null); then
    # A new file not yet added is built too, and describe does not count it.
    [ -n "$(git -C "$root" status --porcelain)" ] && described="${described%-dirty}-dirty"
    identity="$described, branch $(git -C "$root" rev-parse --abbrev-ref HEAD)"
fi
echo "$identity, built $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$out"
