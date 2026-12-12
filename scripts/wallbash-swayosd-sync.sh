#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

if [[ $# -ne 2 ]]; then
    printf 'Usage: %s MODE ACCENT_HEX\n' "$0" >&2
    exit 2
fi

MODE="$1"
ACCENT="${2#\#}"
[[ "$MODE" == "light" || "$MODE" == "dark" ]] || exit 2
[[ "$ACCENT" =~ ^[[:xdigit:]]{6}$ ]] || exit 2

STYLE_DIR="$HOME/.config/swayosd"
STYLE_FILE="$STYLE_DIR/style.css"
mkdir -p "$STYLE_DIR"

python3 - "$MODE" "$ACCENT" "$STYLE_FILE" <<'PY'
from colorsys import hls_to_rgb, rgb_to_hls
from pathlib import Path
import sys

mode, raw, destination = sys.argv[1:]
rgb = tuple(int(raw[i:i + 2], 16) / 255 for i in (0, 2, 4))
hue, _, source_saturation = rgb_to_hls(*rgb)

def color(lightness, saturation):
    channels = hls_to_rgb(hue, lightness, saturation)
    return tuple(round(channel * 255) for channel in channels)

def hex_color(value):
    return "#" + "".join(f"{channel:02x}" for channel in value)

def rgba(value, alpha):
    return f"rgba({value[0]}, {value[1]}, {value[2]}, {alpha})"

muted_saturation = min(source_saturation * 0.22, 0.12)
accent_saturation = 0.58 if source_saturation >= 0.12 else 0.0

if mode == "dark":
    background = color(0.12, muted_saturation)
    border = color(0.34, muted_saturation)
    foreground = color(0.94, muted_saturation)
    track = color(0.78, muted_saturation)
    accent = color(0.63, accent_saturation)
    background_alpha = 0.94
    border_alpha = 0.34
    track_alpha = 0.20
else:
    background = color(0.96, muted_saturation)
    border = color(0.76, muted_saturation)
    foreground = color(0.17, muted_saturation)
    track = color(0.25, muted_saturation)
    accent = color(0.43, accent_saturation)
    background_alpha = 0.96
    border_alpha = 0.42
    track_alpha = 0.18

css = f"""window#osd {{
  border-radius: 999px;
  border: 1px solid {rgba(border, border_alpha)};
  background: {rgba(background, background_alpha)};
}}

#container {{
  margin: 14px;
}}

window#osd image,
window#osd label {{
  color: {hex_color(foreground)};
}}

window#osd progressbar:disabled,
window#osd image:disabled {{
  opacity: 0.5;
}}

window#osd progressbar,
window#osd segmentedprogress {{
  min-height: 6px;
  border-radius: 999px;
  background: transparent;
  border: none;
}}

window#osd trough,
window#osd segment {{
  min-height: inherit;
  border-radius: inherit;
  border: none;
  background: {rgba(track, track_alpha)};
}}

window#osd progress,
window#osd segment.active {{
  min-height: inherit;
  border-radius: inherit;
  border: none;
  background: {hex_color(accent)};
}}

window#osd segment {{
  margin-left: 8px;
}}

window#osd segment:first-child {{
  margin-left: 0;
}}
"""

path = Path(destination)
temporary = path.with_suffix(path.suffix + ".tmp")
temporary.write_text(css, encoding="utf-8")
temporary.replace(path)
PY

if systemctl --user is-active --quiet swayosd.service 2>/dev/null; then
    systemctl --user restart swayosd.service
fi

printf '[swayosd-theme] Applied %s mode with the current Wallbash accent.\n' "$MODE"
