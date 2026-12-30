#!/bin/sh
# tools/upload_testflight.sh with made-up values and a stand-in for xcodebuild: tools/test_upload_testflight.sh
# Nothing is uploaded.
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -eu
tools=$(cd "$(dirname "$0")" && pwd)
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo/tools" "$tmp/bin"
cp "$tools/upload_testflight.sh" "$tools/guard_write.sh" "$tools/usage.sh" "$tmp/repo/tools/"
# Echoes its command line, as xcodebuild does, and leaves a mark that it ran.
cat >"$tmp/bin/xcodebuild" <<STUB
#!/bin/sh
echo "Command line invocation: \$*"
touch "$tmp/ran"
exit \${STUB_EXIT:-0}
STUB
chmod +x "$tmp/bin/xcodebuild"
export PATH="$tmp/bin:$PATH"
unset ORNA_GOGGLES_ASC_ENV
cd "$tmp"

fail() { echo "FAIL: $*" >&2; echo "$out" >&2; exit 1; }
run() { code=0; out=$("$tmp/repo/tools/upload_testflight.sh" "$@" 2>&1) || code=$?; }
clean() { case $out in *made-up*) fail "a value was printed" ;; esac; }
stops() { # part of the message, arguments...
    want=$1
    shift
    run "$@"
    [ "$code" = 1 ] || fail "wanted exit 1 ($want), got $code"
    case $out in *"$want"*) ;; *) fail "wanted the message: $want" ;; esac
    [ ! -e "$tmp/ran" ] || fail "xcodebuild was run ($want)"
    clean
}
env_file() { # key ID, issuer ID, key path
    printf "APP_STORE_CONNECT_API_KEY_KEY_ID='%s'\nAPP_STORE_CONNECT_API_KEY_ISSUER_ID='%s'\nAPP_STORE_CONNECT_API_KEY_KEY_FILEPATH='%s'\n" "$1" "$2" "$3" >asc.env
}
key="$tmp/made-up key.p8"
echo made-up >"$key"

stops "no env file"
stops "cannot read the env file" --env-file none
env_file made-up-id made-up-issuer "$key"
stops "no archive" --env-file asc.env
mkdir -p repo/build/Goggles.xcarchive
env_file '' made-up-issuer "$key"
# A value in the caller's environment does not stand in for one missing from the file.
export APP_STORE_CONNECT_API_KEY_KEY_ID=made-up-other
stops "APP_STORE_CONNECT_API_KEY_KEY_ID is not set" --env-file asc.env
unset APP_STORE_CONNECT_API_KEY_KEY_ID
env_file made-up-id '' "$key"
stops "APP_STORE_CONNECT_API_KEY_ISSUER_ID is not set" --env-file asc.env
env_file made-up-id made-up-issuer ''
stops "APP_STORE_CONNECT_API_KEY_KEY_FILEPATH is not set" --env-file asc.env
env_file made-up-id made-up-issuer made-up.p8
stops "not an absolute path" --env-file asc.env
env_file made-up-id made-up-issuer "$tmp/made-up-gone.p8"
stops "missing, empty or unreadable" --env-file asc.env
echo "APP_STORE_CONNECT_API_KEY_KEY_ID='made-up" >asc.env
stops "fails when read" --env-file asc.env

env_file made-up-id made-up-issuer "$key"
run --env-file asc.env --dry-run
[ "$code" = 0 ] && [ ! -e "$tmp/ran" ] || fail "dry run"
clean
ORNA_GOGGLES_ASC_ENV="asc.env" run --dry-run
[ "$code" = 0 ] && [ ! -e "$tmp/ran" ] || fail "dry run with the variable"

run --env-file asc.env
[ "$code" = 0 ] && [ -e "$tmp/ran" ] || fail "upload with the stand-in"
case $out in *'-authenticationKeyPath *** -authenticationKeyID *** -authenticationKeyIssuerID ***'*) ;; *) fail "the values are not hidden" ;; esac
clean
export STUB_EXIT=70
run --env-file asc.env
[ "$code" = 70 ] || fail "a failed upload must fail, got $code"

echo "upload_testflight: all tests passed"
