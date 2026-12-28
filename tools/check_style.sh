#!/bin/sh
# Fails when a page styles a button itself. The roles in docs/developer/style.md are modifiers in App/Theme.swift,
# so that a page cannot drift from them. Run from the repository root: tools/check_style.sh
found=$(grep -n "\.buttonStyle(" App/*.swift | grep -v "^App/Theme.swift")
# A red button that asks before it acts is a page's own action, not one of a dialog or a menu.
rows=$(grep -nE 'role: \.destructive\) \{ asks[A-Za-z]* = true' App/*.swift)
[ -z "$found$rows" ] && echo "No page styles a button itself, and every destructive action is a button." && exit 0
[ -z "$found" ] || { echo "Use a role from App/Theme.swift (see docs/developer/style.md):"; echo "$found"; }
[ -z "$rows" ] || { echo "Use DestructiveButton from App/Theme.swift (see docs/developer/style.md):"; echo "$rows"; }
exit 1
