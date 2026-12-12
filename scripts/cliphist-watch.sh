#!/usr/bin/env bash
# Seed the current text selections, then keep both Wayland clipboards in sync.
set -Eeuo pipefail

for cmd in wl-paste cliphist; do
    command -v "$cmd" >/dev/null 2>&1 || {
        printf '[cliphist-watch] Missing command: %s\n' "$cmd" >&2
        exit 1
    }
done

SELECTION_TMP="$(mktemp)"
pids=()
cleanup() {
    for pid in "${pids[@]}"; do
        kill "$pid" 2>/dev/null || true
    done
    wait 2>/dev/null || true
    rm -f "$SELECTION_TMP"
}
trap cleanup EXIT INT TERM

store_current_selection() {
    local label="$1"
    shift

    : > "$SELECTION_TMP"
    if "$@" --type text --no-newline > "$SELECTION_TMP" 2>/dev/null &&
       [[ -s "$SELECTION_TMP" ]]; then
        if cliphist store < "$SELECTION_TMP"; then
            printf '[cliphist-watch] Imported the current %s selection.\n' "$label"
        fi
    fi
}

# The watcher only sees changes after it starts. Seed selections that already
# exist so opening the picker immediately after login does not look empty.
store_current_selection "clipboard" wl-paste
store_current_selection "primary selection" wl-paste --primary

wl-paste --type text --watch cliphist store &
pids+=("$!")
wl-paste --primary --type text --watch cliphist store &
pids+=("$!")

# If either watcher exits, systemd restarts both.
wait -n "${pids[@]}"
exit 1
