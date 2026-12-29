#!/bin/sh
# Fails when two sections of Settings are headed for the same thing, or a page styles a button itself. The roles
# in docs/developer/style.md are modifiers in App/Theme.swift,
# so that a page cannot drift from them. Run from the repository root: tools/check_style.sh
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
found=$(grep -n "\.buttonStyle(" App/*.swift | grep -v "^App/Theme.swift")
# A red button that asks before it acts is a page's own action, not one of a dialog or a menu.
rows=$(grep -nE 'role: \.destructive\) \{ asks[A-Za-z]* = true' App/*.swift)
# Two headings of the Settings page with a word in common are taken to be one feature's, which has one section.
# It does not see the same feature named in other words, a section without a heading, or the pages behind Settings.
headings=$(awk '/^struct /{on = /^struct SettingsView/} on' App/Settings.swift | grep -o 'Heading("[^"]*")' | cut -d'"' -f2)
[ -n "$headings" ] || { echo "No section heading found on the Settings page: mend the check in tools/check_style.sh."; exit 1; }
twice=$(echo "$headings" | tr 'A-Z' 'a-z' | awk '{split("", own); for (i = 1; i <= NF; i++) if (!own[$i]++) n[$i]++} END {for (w in n) if (n[w] > 1) print w}')
[ -z "$found$rows$twice" ] && echo "No page styles a button itself, every destructive action is a button, and no two sections of Settings share a word." && exit 0
[ -z "$found" ] || { echo "Use a role from App/Theme.swift (see docs/developer/style.md):"; echo "$found"; }
[ -z "$rows" ] || { echo "Use DestructiveButton from App/Theme.swift (see docs/developer/style.md):"; echo "$rows"; }
[ -z "$twice" ] || { echo "Two sections of Settings are headed for the same thing (make them one):"; echo "$headings" | grep -iwF "$twice"; }
exit 1
