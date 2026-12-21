#!/usr/bin/env bash
# Generate and apply a KDE KColorScheme from the current Wallbash palette.
set -Eeuo pipefail

if [[ $# -ne 3 ]]; then
    printf 'Usage: %s MODE BACKGROUND_HEX ACCENT_HEX\n' "$0" >&2
    exit 2
fi

MODE="$1"
BACKGROUND="${2#\#}"
SOURCE_ACCENT="${3#\#}"
[[ "$MODE" == "light" || "$MODE" == "dark" ]] || exit 2
[[ "$BACKGROUND" =~ ^[[:xdigit:]]{6}$ && "$SOURCE_ACCENT" =~ ^[[:xdigit:]]{6}$ ]] || exit 2
command -v kwriteconfig6 >/dev/null 2>&1 || {
    printf '[kde-theme] kwriteconfig6 not found; install kconfig.\n' >&2
    exit 1
}

python3 - "$MODE" "$BACKGROUND" "$SOURCE_ACCENT" "$HOME/.local/share/color-schemes/MyRice-Wallbash.colors" <<'PY'
from colorsys import rgb_to_hls, hls_to_rgb
from pathlib import Path
import sys

mode, bg_hex, source_hex, output = sys.argv[1:]
def rgb(value):
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))
def fmt(value):
    return ",".join(str(max(0, min(255, round(channel)))) for channel in value)
def mix(a, b, amount):
    return tuple(x * (1 - amount) + y * amount for x, y in zip(a, b))

background = rgb(bg_hex.upper())
source = rgb(source_hex.upper())
hue, _, _ = rgb_to_hls(*(channel / 255 for channel in source))
# Keep the wallpaper hue, but make the accent usable for selected controls.
lightness = 0.60 if mode == "dark" else 0.46
saturation = 0.62 if mode == "dark" else 0.58
accent = tuple(channel * 255 for channel in hls_to_rgb(hue, lightness, saturation))
foreground = (235, 235, 240) if mode == "dark" else (32, 32, 38)
muted = (170, 170, 180) if mode == "dark" else (92, 92, 102)
surface = mix(background, (0, 0, 0) if mode == "dark" else (255, 255, 255), 0.12)
alternate = mix(surface, foreground, 0.045)
button = mix(surface, foreground, 0.035)
tooltip_bg = mix(surface, foreground, 0.10)
selection_text = (255, 255, 255)

sections = {
    "General": [
        ("Name", "MyRice-Wallbash"),
        ("ColorScheme", "MyRice-Wallbash"),
        ("AccentColor", fmt(accent)),
        ("shadeSortColumn", "true"),
    ],
    # KDE uses the Header color set for titlebars, menubars and headerbars.
    # Defining it explicitly prevents dark fallback text on the generated dark surfaces.
    "Colors:Header": [
        ("BackgroundNormal", fmt(surface)), ("BackgroundAlternate", fmt(alternate)),
        ("ForegroundNormal", fmt(foreground)), ("ForegroundInactive", fmt(muted)),
        ("ForegroundActive", fmt(foreground)), ("ForegroundLink", fmt(accent)),
        ("ForegroundVisited", fmt(accent)), ("DecorationFocus", fmt(accent)),
        ("DecorationHover", fmt(accent)),
    ],
    "Colors:Window": [
        ("BackgroundNormal", fmt(background)), ("BackgroundAlternate", fmt(alternate)),
        ("ForegroundNormal", fmt(foreground)), ("ForegroundInactive", fmt(muted)),
        ("ForegroundActive", fmt(foreground)), ("ForegroundLink", fmt(accent)),
        ("ForegroundVisited", fmt(accent)), ("DecorationFocus", fmt(accent)),
        ("DecorationHover", fmt(accent)),
    ],
    "Colors:View": [
        ("BackgroundNormal", fmt(surface)), ("BackgroundAlternate", fmt(alternate)),
        ("ForegroundNormal", fmt(foreground)), ("ForegroundInactive", fmt(muted)),
        ("ForegroundLink", fmt(accent)), ("ForegroundVisited", fmt(accent)),
        ("DecorationFocus", fmt(accent)), ("DecorationHover", fmt(accent)),
    ],
    "Colors:Button": [
        ("BackgroundNormal", fmt(button)), ("BackgroundAlternate", fmt(alternate)),
        ("ForegroundNormal", fmt(foreground)), ("ForegroundInactive", fmt(muted)),
        ("ForegroundActive", fmt(foreground)), ("ForegroundLink", fmt(accent)),
        ("DecorationFocus", fmt(accent)), ("DecorationHover", fmt(accent)),
    ],
    "Colors:Selection": [
        ("BackgroundNormal", fmt(accent)), ("BackgroundAlternate", fmt(accent)),
        ("ForegroundNormal", fmt(selection_text)), ("ForegroundInactive", fmt(selection_text)),
        ("ForegroundActive", fmt(selection_text)), ("ForegroundLink", fmt(selection_text)),
        ("DecorationFocus", fmt(accent)), ("DecorationHover", fmt(accent)),
    ],
    "Colors:Tooltip": [
        ("BackgroundNormal", fmt(tooltip_bg)), ("BackgroundAlternate", fmt(surface)),
        ("ForegroundNormal", fmt(foreground)), ("ForegroundInactive", fmt(muted)),
        ("ForegroundLink", fmt(accent)),
    ],
    "Colors:Complementary": [
        ("BackgroundNormal", fmt(surface)), ("BackgroundAlternate", fmt(alternate)),
        ("ForegroundNormal", fmt(foreground)), ("ForegroundInactive", fmt(muted)),
        ("ForegroundActive", fmt(foreground)), ("ForegroundLink", fmt(accent)),
        ("DecorationFocus", fmt(accent)), ("DecorationHover", fmt(accent)),
    ],
    "WM": [
        ("activeBackground", fmt(surface)), ("activeForeground", fmt(foreground)),
        ("inactiveBackground", fmt(alternate)), ("inactiveForeground", fmt(muted)),
    ],
}
content = []
for section, values in sections.items():
    content.append(f"[{section}]")
    content.extend(f"{key}={value}" for key, value in values)
    content.append("")
path = Path(output)
path.parent.mkdir(parents=True, exist_ok=True)
tmp = path.with_suffix(path.suffix + ".tmp")
tmp.write_text("\n".join(content), encoding="utf-8")
tmp.replace(path)
PY

ACCENT_RGB="$(python3 - "$SOURCE_ACCENT" "$MODE" <<'PY'
from colorsys import rgb_to_hls, hls_to_rgb
import sys
value, mode = sys.argv[1:]
rgb = tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))
h, _, _ = rgb_to_hls(*rgb)
l, s = ((0.60, 0.62) if mode == "dark" else (0.46, 0.58))
print(",".join(str(round(c * 255)) for c in hls_to_rgb(h, l, s)))
PY
)"

# kdeglobals is the shared configuration consumed by KColorScheme and KDE Qt apps.
kwriteconfig6 --file "$HOME/.config/kdeglobals" --group General --key ColorScheme MyRice-Wallbash
kwriteconfig6 --file "$HOME/.config/kdeglobals" --group General --key AccentColor "$ACCENT_RGB"
kwriteconfig6 --file "$HOME/.config/kdeglobals" --group Icons --key Theme Tela-circle-dracula

printf '[kde-theme] Applied %s palette and accent (%s). Restart Kate to load the new Qt palette.\n' "$MODE" "$ACCENT_RGB"
