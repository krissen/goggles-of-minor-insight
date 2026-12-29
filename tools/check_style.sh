#!/bin/sh
# Fails when a page styles a button itself. The roles in docs/developer/style.md are modifiers in App/Theme.swift,
# so that a page cannot drift from them. Run from the repository root: tools/check_style.sh
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
found=$(grep -n "\.buttonStyle(" App/*.swift | grep -v "^App/Theme.swift")
[ -z "$found" ] && echo "No page styles a button itself." && exit 0
echo "Use a role from App/Theme.swift (see docs/developer/style.md):"; echo "$found"; exit 1
