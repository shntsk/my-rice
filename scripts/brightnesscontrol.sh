#!/usr/bin/env bash
set -Eeuo pipefail

action="${1:-}"
step="${2:-5}"

case "$action" in
    i) brightnessctl set "+${step}%" >/dev/null ;;
    d) brightnessctl set "${step}%-" >/dev/null ;;
    *) echo "Usage: $0 i|d [step]" >&2; exit 2 ;;
esac

value="$(brightnessctl -m | awk -F, '{gsub(/%/, "", $5); print $5; exit}')"
[[ -n "$value" ]] || value=0
notify-send -a "my-rice-brightness" -t 900 -h "int:value:$value" "Brightness" "$value%"
