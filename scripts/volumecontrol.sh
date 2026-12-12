#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
    echo "Usage: $0 -o|-i i|d|m [step]" >&2
    exit 2
}

device=""
while getopts ":oi" opt; do
    case "$opt" in
        o) device="@DEFAULT_AUDIO_SINK@" ;;
        i) device="@DEFAULT_AUDIO_SOURCE@" ;;
        *) usage ;;
    esac
done
shift "$((OPTIND - 1))"

[[ -n "$device" && $# -ge 1 ]] || usage
action="$1"
step="${2:-5}"

case "$action" in
    i) wpctl set-volume "$device" "${step}%+" -l 1.0 ;;
    d) wpctl set-volume "$device" "${step}%-" ;;
    m) wpctl set-mute "$device" toggle ;;
    *) usage ;;
esac

state="$(wpctl get-volume "$device" 2>/dev/null || true)"
percent="$(awk '{printf "%d", $2 * 100}' <<<"$state")"
[[ -n "$percent" ]] || percent=0

if [[ "$state" == *"[MUTED]"* ]]; then
    notify-send -a "my-rice-volume" -t 900 -h int:value:0 "Muted" "$device"
else
    label="Output volume"
    [[ "$device" == "@DEFAULT_AUDIO_SOURCE@" ]] && label="Microphone volume"
    notify-send -a "my-rice-volume" -t 900 -h "int:value:$percent" "$label" "$percent%"
fi
