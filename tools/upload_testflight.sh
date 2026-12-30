#!/bin/bash
# Uploads build/Goggles.xcarchive to TestFlight, for internal testing only: tools/upload_testflight.sh [--env-file FILE] [--dry-run]
# Make the archive first, as docs/developer/building.md says under TestFlight.
# The App Store Connect API key is named in an env file, given with --env-file or in ORNA_GOGGLES_ASC_ENV. It is a shell
# file that sets APP_STORE_CONNECT_API_KEY_KEY_ID, APP_STORE_CONNECT_API_KEY_ISSUER_ID and
# APP_STORE_CONNECT_API_KEY_KEY_FILEPATH, the absolute path of the .p8 file. Quote the values.
# --dry-run checks all of this and writes the export options, but does not upload.
# The three values are replaced by *** in what xcodebuild prints. Tested by tools/test_upload_testflight.sh.
set -euo pipefail

die() { echo "upload_testflight: $*" >&2; exit 1; }
help() { /usr/bin/sed -n '2,/^[^#]/s/^# \{0,1\}//p' "$0"; }

env_file=${ORNA_GOGGLES_ASC_ENV:-} dry_run=''
while [ $# -gt 0 ]; do
    case $1 in
        -h | --help) help; exit 0 ;;
        --dry-run) dry_run=1 ;;
        --env-file)
            [ $# -ge 2 ] || die "--env-file needs a file"
            env_file=$2
            shift
            ;;
        *) echo "upload_testflight: unknown argument $1" >&2; help >&2; exit 2 ;;
    esac
    shift
done

[ -n "$env_file" ] || die "no env file: give --env-file FILE or set ORNA_GOGGLES_ASC_ENV"
[ -f "$env_file" ] && [ -r "$env_file" ] || die "cannot read the env file $env_file"
case $env_file in */*) ;; *) env_file=./$env_file ;; esac
names='APP_STORE_CONNECT_API_KEY_KEY_ID APP_STORE_CONNECT_API_KEY_ISSUER_ID APP_STORE_CONNECT_API_KEY_KEY_FILEPATH'
# Only the file counts, not what the caller's environment happens to hold.
# shellcheck disable=SC2086  # three names
unset $names
# What the shell says about a broken line can quote a value, so it is not shown.
# shellcheck source=/dev/null
(. "$env_file") >/dev/null 2>&1 || die "the env file $env_file fails when read; check its quoting"
# shellcheck source=/dev/null
. "$env_file" >/dev/null 2>&1
for name in $names; do
    [ -n "${!name:-}" ] || die "$name is not set in $env_file"
done
key_id=$APP_STORE_CONNECT_API_KEY_KEY_ID
issuer_id=$APP_STORE_CONNECT_API_KEY_ISSUER_ID
key=$APP_STORE_CONNECT_API_KEY_KEY_FILEPATH
case $key in /*) ;; *) die "APP_STORE_CONNECT_API_KEY_KEY_FILEPATH is not an absolute path" ;; esac
[ -f "$key" ] && [ -r "$key" ] && [ -s "$key" ] || die "the key file in APP_STORE_CONNECT_API_KEY_KEY_FILEPATH is missing, empty or unreadable"

root=$(cd "$(dirname "$0")/.." && pwd)
archive=$root/build/Goggles.xcarchive
[ -d "$archive" ] || die "no archive at build/Goggles.xcarchive; make it first"
export_dir=$("$root/tools/guard_write.sh" "$root/build/export")

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
options=$tmp/export.plist
plutil -create xml1 "$options"
plutil -insert method -string app-store-connect "$options"
plutil -insert destination -string upload "$options"
plutil -insert testFlightInternalTestingOnly -bool true "$options"
plutil -insert manageAppVersionAndBuildNumber -bool false "$options"

if [ -n "$dry_run" ]; then
    echo "dry run: the key and the archive are in place; nothing was uploaded"
    exit 0
fi

# xcodebuild prints its own command line, with the three values in it.
hide() {
    while IFS= read -r line || [ -n "$line" ]; do
        line=${line//"$key"/***}
        line=${line//"$key_id"/***}
        printf '%s\n' "${line//"$issuer_id"/***}"
    done
}
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_dir" \
    -exportOptionsPlist "$options" -allowProvisioningUpdates \
    -authenticationKeyPath "$key" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer_id" 2>&1 | hide
