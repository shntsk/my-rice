#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
    echo "Usage: $0 -o|-i i|d|m [step]" >&2
    exit 2
}

device=""
while getopts ":oi" opt; do
    case "$opt" in
        o) device="output" ;;
        i) device="input" ;;
        *) usage ;;
    esac
done
shift "$((OPTIND - 1))"

[[ -n "$device" && $# -ge 1 ]] || usage
action="$1"
step="${2:-5}"

[[ "$step" =~ ^[0-9]+$ ]] || usage
(( step > 0 && step <= 100 )) || usage

case "$action" in
    i) change="+$step" ;;
    d) change="-$step" ;;
    m) change="mute-toggle" ;;
    *) usage ;;
esac

exec swayosd-client "--${device}-volume" "$change" --max-volume 100
