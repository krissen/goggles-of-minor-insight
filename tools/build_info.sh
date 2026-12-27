#!/bin/sh
# Writes which build this is to the file given: tools/build_info.sh OUTPUT. The app's build runs it (project.yml).
root=$(cd "$(dirname "$0")/.." && pwd)
identity=unknown
# Only a repository of our own: git would otherwise answer for one that the folder happens to lie in.
if [ -e "$root/.git" ] && described=$(git -C "$root" describe --tags --always --dirty 2>/dev/null); then
    identity="$described, branch $(git -C "$root" rev-parse --abbrev-ref HEAD)"
fi
echo "$identity, built $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$1"
