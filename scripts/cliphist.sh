#!/usr/bin/env bash
set -Eeuo pipefail

command -v cliphist >/dev/null 2>&1 || {
    notify-send "Clipboard history" "Install cliphist to use this shortcut."
    exit 1
}
command -v fuzzel >/dev/null 2>&1 || exit 1

selection="$(cliphist list | fuzzel --dmenu --prompt='Clipboard> ' || true)"
[[ -n "$selection" ]] || exit 0
cliphist decode <<<"$selection" | wl-copy
