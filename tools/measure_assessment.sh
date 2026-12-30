#!/bin/sh
# Builds tools/measure_assessment.swift and runs it over every item screen under the folders and files given:
#   tools/measure_assessment.sh ~/path/to/local [NEW_SCREENSHOT.jpg ...]
# Images are read with tools/ocr.swift, once each (kept in local/assess/ocr.txt); log*.txt and other .txt files
# given by name are taken as they are. See the head of the .swift file for how to read the result.
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -eu
[ $# -gt 0 ] || { echo "usage: $0 FOLDER_OR_FILE..." >&2; exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd)
out=$root/local/assess
"$root/tools/guard_write.sh" "$out" >/dev/null
mkdir -p "$out"
touch "$out/ocr.txt"
find "$@" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | while IFS= read -r image; do
    grep -qxF "== $image" "$out/ocr.txt" || printf '%s\n' "$image"
done > "$out/new.txt"
[ ! -s "$out/new.txt" ] || tr '\n' '\0' < "$out/new.txt" | xargs -0 swift "$root/tools/ocr.swift" >> "$out/ocr.txt"
swiftc -parse-as-library -o "$out/measure" "$root/tools/measure_assessment.swift" "$root"/Sources/GogglesCore/*.swift
{ find "$@" -type f -name 'log*.txt'; for file; do case $file in *.txt) printf '%s\n' "$file" ;; esac; done; } | sort -u | tr '\n' '\0' |
    xargs -0 "$out/measure" "$root/Sources/GogglesCore/Resources/items.json" "$out/ocr.txt" > "$out/result.txt"
sed -n '/^item screens/,$p' "$out/result.txt"
echo "every screen: $out/result.txt"
