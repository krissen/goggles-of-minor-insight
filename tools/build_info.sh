#!/bin/sh
# Writes which build this is to the file given: tools/build_info.sh OUTPUT. The app's build runs it (project.yml).
# It also fails the build when the app or its keyboard is built for another device than the iPhone: anything more makes
# App Store Connect ask for every orientation, and the app is portrait only.
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
root=$(cd "$(dirname "$0")/.." && pwd)
out=$("$root/tools/guard_write.sh" "$1") || exit 1
if [ "${TARGETED_DEVICE_FAMILY:-1}" != 1 ]; then
    echo "error: TARGETED_DEVICE_FAMILY is $TARGETED_DEVICE_FAMILY, wanted 1" >&2
    exit 1
fi
# The extensions are embedded by now, and each has its own setting.
for plist in "${TARGET_BUILD_DIR:-}/${PLUGINS_FOLDER_PATH:-}"/*.appex/Info.plist; do
    [ -f "$plist" ] || continue
    family=$(plutil -extract UIDeviceFamily json -o - "$plist")
    if [ "$family" != "[1]" ]; then
        echo "error: UIDeviceFamily is $family in $plist, wanted [1]" >&2
        exit 1
    fi
done
identity=unknown
# Only a repository of our own: git would otherwise answer for one that the folder happens to lie in.
if [ -e "$root/.git" ] && described=$(git -C "$root" describe --tags --always --dirty 2>/dev/null); then
    # A new file not yet added is built too, and describe does not count it.
    [ -n "$(git -C "$root" status --porcelain)" ] && described="${described%-dirty}-dirty"
    identity="$described, branch $(git -C "$root" rev-parse --abbrev-ref HEAD)"
fi
echo "$identity, built $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$out"
