#!/bin/sh
# Tries the introduction in the simulator: the notification question comes after it, by button and by dragging it down,
# it does not come back, and an empty intro.json brings it back. Saves pictures of the question in the folder.
# The app is tools/preview_pages.sh's, started as the app starts, with a stand-in for the capture.
# Usage: tools/intro_probe.sh <folder>
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -e
PREVIEW_PROBE="$(cd "$(dirname "$0")" && pwd)/intro_probe.swift" exec "$(dirname "$0")/preview_pages.sh" "$1"
