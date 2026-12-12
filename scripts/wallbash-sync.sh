#!/usr/bin/env bash
# Regenerate Niri and Suzuha colors from the wallpaper selected by Suzuha.

set -Eeuo pipefail
IFS=$'\n\t'

STATE_DIR="$HOME/.local/state/amane"
SELECTION_FILE="$STATE_DIR/wallpaper-selection"
PALETTE_FILE="$STATE_DIR/wallbash-palette"
NIRI_DIR="$HOME/.config/niri"
NIRI_THEME="$NIRI_DIR/wallbash.kdl"
CACHE_PREFIX="${XDG_CACHE_HOME:-$HOME/.cache}/my-rice/wallpaper"
AMANE_BIN="$HOME/.cargo/bin/amane"

WALLPAPER="${1:-}"
if [[ -z "$WALLPAPER" ]]; then
    [[ -f "$SELECTION_FILE" ]] || exit 0
    WALLPAPER="$(<"$SELECTION_FILE")"
    WALLPAPER="${WALLPAPER#file://}"
fi

[[ -f "$WALLPAPER" ]] || {
    printf '[wallbash] Wallpaper not available yet: %s\n' "$WALLPAPER" >&2
    exit 0
}

GENERATOR="$HOME/.local/bin/wallbash-colors.sh"
[[ -x "$GENERATOR" ]] || {
    echo "[wallbash] Generator not installed: $GENERATOR" >&2
    exit 1
}

mkdir -p "$STATE_DIR" "$NIRI_DIR" "$(dirname "$CACHE_PREFIX")"

PALETTE_DCOL="$("$GENERATOR" "$WALLPAPER" "$CACHE_PREFIX")"
# The generator writes only known hex values and assignments.
# shellcheck disable=SC1090
source "$PALETTE_DCOL"

for name in dcol_mode dcol_pry1 dcol_pry2 dcol_pry4 dcol_4xa1 dcol_4xa2; do
    [[ -n "${!name:-}" ]] || {
        echo "[wallbash] Missing generated palette value: $name" >&2
        exit 1
    }
done

PALETTE_TMP="${PALETTE_FILE}.tmp"
cat > "$PALETTE_TMP" <<EOF
mode=$dcol_mode
background=#$dcol_pry1
accent=#$dcol_pry4
EOF
mv -f "$PALETTE_TMP" "$PALETTE_FILE"

NIRI_TMP="${NIRI_THEME}.tmp"
cat > "$NIRI_TMP" <<EOF
// Generated from the current wallpaper by my-rice. Do not edit manually.
layout {
    background-color "transparent"

    // Match the Wallbash colors used by Suzuha.
    focus-ring {
        off
    }

    border {
        on
        width 2
        active-gradient from="#${dcol_pry4}ff" to="#${dcol_4xa1}ff" angle=45
        inactive-gradient from="#${dcol_pry1}ff" to="#${dcol_pry2}ff" angle=45
    }
}

overview {
    backdrop-color "#${dcol_4xa2}"
}

// Suzuha controls are loaded as an include, so they also work with an existing Niri config.
binds {
    Mod+Space { spawn "$AMANE_BIN" "ipc" "call" "launcher" "toggle"; }
    Mod+Shift+W { spawn "$AMANE_BIN" "ipc" "call" "wallpaper" "toggle"; }
    Mod+Shift+C { spawn "$AMANE_BIN" "ipc" "call" "control" "toggle"; }
    Mod+Ctrl+Alt+U { spawn "$AMANE_BIN" "ipc" "call" "utility" "toggle"; }
    Mod+Ctrl+Alt+L { spawn "$AMANE_BIN" "ipc" "call" "lock"; }
}

// Suzuha's background layer must be part of Niri's Overview backdrop.
layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF
mv -f "$NIRI_TMP" "$NIRI_THEME"

# Amane redraws its windows after an IPC call. The patched Suzuha handler is a no-op.
if [[ -x "$AMANE_BIN" ]]; then
    "$AMANE_BIN" ipc call wallbash >/dev/null 2>&1 || true
fi

printf '[wallbash] Applied %s palette to Niri and Suzuha.\n' "$WALLPAPER"
