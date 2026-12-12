#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 2 ]]; then
    printf 'Usage: %s MODE ACCENT_HEX\n' "$0" >&2
    exit 2
fi

MODE="$1"
ACCENT="${2#\#}"
[[ "$MODE" == "light" || "$MODE" == "dark" ]] || exit 2
[[ "$ACCENT" =~ ^[[:xdigit:]]{6}$ ]] || exit 2

THEME_DIR="$HOME/.config/rsclip/themes"
THEME_FILE="$THEME_DIR/my-rice-wallbash.toml"
mkdir -p "$THEME_DIR"

python3 - "$MODE" "$ACCENT" "$THEME_FILE" <<'PY'
from colorsys import rgb_to_hls, hls_to_rgb
from pathlib import Path
import sys

mode, raw, destination = sys.argv[1:]
rgb = tuple(int(raw[i:i + 2], 16) / 255 for i in (0, 2, 4))
hue, _, _ = rgb_to_hls(*rgb)
accent_lightness = 0.62 if mode == "dark" else 0.43
hover_lightness = 0.70 if mode == "dark" else 0.51
saturation = 0.58
accent = tuple(round(c * 255) for c in hls_to_rgb(hue, accent_lightness, saturation))
hover = tuple(round(c * 255) for c in hls_to_rgb(hue, hover_lightness, saturation))

def hex_color(value):
    return "#" + "".join(f"{channel:02x}" for channel in value)

def luminance(value):
    channels = [c / 255 for c in value]
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]

accent_text = "#17131f" if luminance(accent) > 0.42 else "#ffffff"
if mode == "dark":
    values = {
        "shell_bg": "rgba(19, 19, 24, 0.92)",
        "shell_border": "rgba(230, 225, 240, 0.14)",
        "surface": "#27262e",
        "surface_subtle": "rgba(39, 38, 47, 0.78)",
        "surface_overlay": "#1d1c23",
        "preview_bg": "rgba(24, 23, 30, 0.62)",
        "preview_text_bg": "rgba(14, 14, 18, 0.45)",
        "scrim_bg": "rgba(8, 8, 12, 0.55)",
        "text": "#e4e1eb",
        "text_strong": "#f7f4fc",
        "text_muted": "#a7a1b1",
        "text_selected_muted": "#d3ccdc",
        "border": "#4a4653",
        "border_subtle": "rgba(230, 225, 240, 0.08)",
        "border_preview": "rgba(230, 225, 240, 0.10)",
        "border_dialog": "#5c516b",
        "hover_bg": "#383241",
        "selected_bg": "#3f354a",
    }
else:
    values = {
        "shell_bg": "rgba(246, 244, 249, 0.94)",
        "shell_border": "rgba(45, 39, 55, 0.16)",
        "surface": "#ffffff",
        "surface_subtle": "rgba(238, 234, 242, 0.88)",
        "surface_overlay": "#f5f2f8",
        "preview_bg": "rgba(255, 255, 255, 0.72)",
        "preview_text_bg": "rgba(248, 246, 251, 0.88)",
        "scrim_bg": "rgba(25, 22, 30, 0.34)",
        "text": "#34303a",
        "text_strong": "#211e27",
        "text_muted": "#77717f",
        "text_selected_muted": "#514a59",
        "border": "#d4cedb",
        "border_subtle": "rgba(45, 39, 55, 0.10)",
        "border_preview": "rgba(45, 39, 55, 0.12)",
        "border_dialog": "#bcb3c7",
        "hover_bg": "#eee9f4",
        "selected_bg": "#e9e0f1",
    }
values.update({
    "accent": hex_color(accent),
    "accent_hover": hex_color(hover),
    "accent_text": accent_text,
    "destructive": "#6f2d38",
    "destructive_border": "#9a4350",
    "destructive_text": "#fff1f3",
})
content = ["[ui.colors]"] + [f'{key} = "{value}"' for key, value in values.items()]
path = Path(destination)
tmp = path.with_suffix(path.suffix + ".tmp")
tmp.write_text("\n".join(content) + "\n", encoding="utf-8")
tmp.replace(path)
PY

printf '[rsclip-theme] Applied %s mode with wallpaper accent.\n' "$MODE"
