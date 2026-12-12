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
"${1:-}"
step="${2:-5}"

case "$action" in
    i) brightnessctl set "+${step}%" >/dev/null ;;
    d) brightnessctl set "${step}%-" >/dev/null ;;
    *) echo "Usage: $0 i|d [step]" >&2; exit 2 ;;
esac

value="$(brightnessctl -m | awk -F, '{gsub(/%/, "", $5); print $5; exit}')"
[[ -n "$value" ]] || value=0
notify-send -a "my-rice-brightness" -t 900 -h "int:value:$value" "Brightness" "$value%"
