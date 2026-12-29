# shellcheck shell=sh
# Sourced by the shell tools that take no option, before they do anything: . "$(dirname "$0")/usage.sh"
# -h and --help print the comment at the head of the tool; any other argument that starts with "-" is refused.
for argument; do
    case $argument in
        -h | --help) /usr/bin/sed -n '/^# shellcheck/d; 2,/^[^#]/s/^# \{0,1\}//p' "$0"; exit 0 ;;
        -*) echo "unknown argument $argument" >&2; /usr/bin/sed -n '/^# shellcheck/d; 2,/^[^#]/s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
    esac
done
