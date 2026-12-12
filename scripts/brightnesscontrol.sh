#!/usr/bin/env bash
set -Eeuo pipefail

action="${1:-}"
step="${2:-5}"

[[ "$step" =~ ^[0-9]+$ ]] || {
    printf 'Usage: %s i|d [step]\n' "$0" >&2
    exit 2
}
(( step > 0 && step <= 100 )) || {
    printf 'Usage: %s i|d [step]\n' "$0" >&2
    exit 2
}

case "$action" in
    i) change="+$step" ;;
    d) change="-$step" ;;
    *)
        printf 'Usage: %s i|d [step]\n' "$0" >&2
        exit 2
        ;;
esac

exec swayosd-client --brightness "$change"
