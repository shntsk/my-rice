#!/usr/bin/env bash
# Keep GTK, GTK4 and Qt file/application icons on the same 0xrinful palette.
# Also reduce Thunar's oversized default icon view and sidebar icons.

set -Eeuo pipefail

readonly ICON_THEME="Tela-circle-dracula"

update_ini() {
    python3 - "$@" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
section = sys.argv[2]
pairs = {}
for item in sys.argv[3:]:
    key, value = item.split("=", 1)
    pairs[key] = value

lines = path.read_text().splitlines() if path.exists() else []
header = f"[{section}]"
start = next((i for i, line in enumerate(lines) if line.strip() == header), None)

if start is None:
    if lines and lines[-1].strip():
        lines.append("")
    lines.append(header)
    lines.extend(f"{key}={value}" for key, value in pairs.items())
else:
    end = next((i for i in range(start + 1, len(lines))
                if re.match(r"^\s*\[[^]]+\]\s*$", lines[i])), len(lines))
    remaining = set(pairs)
    updated = []
    for line in lines[start + 1:end]:
        match = re.match(r"^\s*([^#;][^=]*)\s*=", line)
        key = match.group(1).strip() if match else None
        if key in pairs:
            if key in remaining:
                updated.append(f"{key}={pairs[key]}")
                remaining.remove(key)
            # Drop duplicate definitions of the keys managed here.
        else:
            updated.append(line)
    for key in pairs:
        if key in remaining:
            updated.append(f"{key}={pairs[key]}")
    lines = lines[:start + 1] + updated + lines[end:]

path.parent.mkdir(parents=True, exist_ok=True)
path.write_text("\n".join(lines).rstrip() + "\n")
PY
}

# GTK 3 / Thunar. Keep the shell's dynamically selected GTK theme untouched.
update_ini "$HOME/.config/gtk-3.0/settings.ini" Settings \
    "gtk-icon-theme-name=$ICON_THEME" \
    "gtk-toolbar-icon-size=GTK_ICON_SIZE_SMALL_TOOLBAR" \
    "gtk-button-images=0" \
    "gtk-menu-images=0"

# Qt 6 applications use the same icon theme through qt6ct.
update_ini "$HOME/.config/qt6ct/qt6ct.conf" Appearance \
    "icon_theme=$ICON_THEME"

# GTK 4 and libadwaita read the icon theme through the desktop interface schema.
if command -v gsettings >/dev/null 2>&1 && \
   gsettings list-schemas | grep -qx 'org.gnome.desktop.interface'; then
    if ! gsettings set org.gnome.desktop.interface icon-theme "$ICON_THEME"; then
        printf '[icons] GTK4 icon-theme will be retried when the Niri session starts.\n' >&2
    fi
else
    printf '[icons] GTK4 icon-theme schema unavailable; GTK3 settings were still written.\n' >&2
fi

# Thunar defaults to 100% icon zoom. Use 50% (32 px), with 16 px sidebar icons.
if command -v xfconf-query >/dev/null 2>&1; then
    set_thunar_setting() {
        local property="$1"
        local value="$2"
        if xfconf-query -c thunar -p "$property" >/dev/null 2>&1; then
            xfconf-query -c thunar -p "$property" --set "$value" || return 1
        else
            xfconf-query -c thunar -p "$property" --create --type string --set "$value" || return 1
        fi
    }

    if ! set_thunar_setting /last-icon-view-zoom-level "50%" || \
       ! set_thunar_setting /last-compact-view-zoom-level "50%" || \
       ! set_thunar_setting /shortcuts-icon-size "16" || \
       ! set_thunar_setting /tree-icon-size "16"; then
        printf '[icons] Thunar sizes will be retried when the Niri session starts.\n' >&2
    fi
else
    printf '[icons] xfconf-query unavailable; Thunar icon sizing was not changed.\n' >&2
fi

printf '[icons] Applied %s and compact Thunar icon sizes.\n' "$ICON_THEME"
