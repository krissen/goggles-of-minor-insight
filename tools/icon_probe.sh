#!/bin/sh
# Builds the app, installs it on the phone, has it post a test notification and saves a screenshot of the banner.
# Shows whether the notification carries the app's icon. The phone must be unlocked.
# Usage: tools/icon_probe.sh <device id> <team id> <screenshot.png>
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -e
device=$1; team=$2; out=$3
out=$("$(dirname "$0")/guard_write.sh" "$out")
cd "$(dirname "$0")/.."
xcodegen generate >/dev/null
xcodebuild -scheme Goggles -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates DEVELOPMENT_TEAM="$team" build 2>&1 | grep -E "error:|BUILD"
xcrun devicectl device install app --device "$device" build/Build/Products/Debug-iphoneos/Goggles.app 2>&1 | grep -E "App installed|error"
xcrun devicectl device process launch --device "$device" --terminate-existing -- io.github.krissen.ornagoggles -testNotification >/dev/null
sleep 2
# Another app in front, since a notification is not shown over the app that posts it.
xcrun devicectl device process launch --device "$device" com.apple.Preferences >/dev/null
sleep 6
xcrun devicectl device capture screenshot --device "$device" --destination "$out" 2>&1 | tail -1
