#!/usr/bin/env bash
# Watch Suzuha's wallpaper-selection file and keep Niri/Amane in sync.

set -Eeuo pipefail
IFS=$'\n\t'

STATE_DIR="$HOME/.local/state/amane"
SELECTION_FILE="$STATE_DIR/wallpaper-selection"
WATCH_DIR="$(dirname "$SELECTION_FILE")"
WATCH_NAME="$(basename "$SELECTION_FILE")"
WALLPAPER_DIR="$HOME/Pictures/Wallpapers/MystiaFin"
SYNC="$HOME/.local/bin/wallbash-sync.sh"

mkdir -p "$WATCH_DIR" "$WALLPAPER_DIR"

sync_current() {
    [[ -f "$SELECTION_FILE" ]] || return 0

    local selected
    selected="$(<"$SELECTION_FILE")"
    selected="${selected#file://}"

    [[ -f "$selected" ]] || return 0
    "$SYNC" "$selected"
}

# On a first install, select the first wallpaper only if Suzuha has no selection yet.
if [[ ! -s "$SELECTION_FILE" ]]; then
    first_wallpaper="$(
        find "$WALLPAPER_DIR" -maxdepth 1 -type f \
            \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \) \
            -print -quit
    )"

    if [[ -n "$first_wallpaper" ]]; then
        printf 'file://%s' "$first_wallpaper" > "$SELECTION_FILE"
    fi
fi

sync_current

command -v inotifywait >/dev/null 2>&1 || {
    echo "[wallbash] inotify-tools is required." >&2
    exit 1
}

inotifywait --monitor --quiet \
    --event close_write,create,moved_to \
    --format '%f' "$WATCH_DIR" |
while IFS= read -r changed; do
    if [[ "$changed" == "$WATCH_NAME" || "$changed" == "settings" ]]; then
        # The settings file also changes when Amane's color mode is switched.
        sleep 0.25
        sync_current
    fi
done
