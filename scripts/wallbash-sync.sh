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
SETTINGS_FILE="$STATE_DIR/settings"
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

COLOR_MODE="auto"
if [[ -f "$SETTINGS_FILE" ]]; then
    saved_mode="$(sed -n 's/^color_mode=//p' "$SETTINGS_FILE" | tail -n1)"
    case "$saved_mode" in
        light|dark) COLOR_MODE="$saved_mode" ;;
    esac
fi
PALETTE_DCOL="$("$GENERATOR" "$WALLPAPER" "$CACHE_PREFIX" "$COLOR_MODE")"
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

# KDE/Kate reads its palette from KColorScheme (kdeglobals), not GTK's color-scheme hint.
KDE_SYNC="$HOME/.local/bin/wallbash-kde-sync.sh"
if [[ -x "$KDE_SYNC" ]]; then
    "$KDE_SYNC" "$dcol_mode" "#$dcol_pry1" "#$dcol_pry4" || \
        printf '[wallbash] KDE palette sync failed; Niri/GTK sync will continue.\n' >&2
fi

RSCLIP_SYNC="$HOME/.local/bin/wallbash-rsclip-sync.sh"
if [[ -x "$RSCLIP_SYNC" ]]; then
    "$RSCLIP_SYNC" "$dcol_mode" "$dcol_pry4" || \
        printf '[wallbash] rsclip palette sync failed; Niri/GTK sync will continue.\n' >&2
fi

SWAYOSD_SYNC="$HOME/.local/bin/wallbash-swayosd-sync.sh"
if [[ -x "$SWAYOSD_SYNC" ]]; then
    "$SWAYOSD_SYNC" "$dcol_mode" "$dcol_pry4" || \
        printf '[wallbash] SwayOSD palette sync failed; other integrations will continue.\n' >&2
fi

# Publish the resolved Light/Dark mode through the desktop settings portal.
# Telegram Desktop's Auto-Night Mode reads Qt's system color-scheme hint;
# the XDG portal/GTK setting must therefore match Suzuha's resolved palette.
if command -v gsettings >/dev/null 2>&1 && \
   gsettings list-schemas | grep -qx 'org.gnome.desktop.interface' && \
   gsettings list-keys org.gnome.desktop.interface | grep -qx 'color-scheme'; then
    case "$dcol_mode" in
        dark)  SYSTEM_COLOR_SCHEME="prefer-dark" ;;
        light) SYSTEM_COLOR_SCHEME="prefer-light" ;;
        *)     SYSTEM_COLOR_SCHEME="default" ;;
    esac
    if ! gsettings set org.gnome.desktop.interface color-scheme "$SYSTEM_COLOR_SCHEME"; then
        printf '[wallbash] Could not publish system color-scheme for Qt applications.\n' >&2
    fi
fi

NIRI_TMP="${NIRI_THEME}.tmp"
cat > "$NIRI_TMP" <<EOF
// Generated from the current wallpaper and Amane color mode. Do not edit manually.
layout {
    background-color "transparent"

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

layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF
mv -f "$NIRI_TMP" "$NIRI_THEME"

# Niri watches included KDL files and reloads wallbash.kdl automatically.

# Amane redraws its windows after an IPC call. The patched Suzuha handler is a no-op.
if [[ -x "$AMANE_BIN" ]]; then
    timeout 5s "$AMANE_BIN" ipc call wallbash >/dev/null 2>&1 || true
fi

printf '[wallbash] Applied %s palette to Niri and Suzuha.\n' "$WALLPAPER"
