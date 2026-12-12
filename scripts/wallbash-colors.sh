#!/usr/bin/env bash
# Wallbash-style wallpaper palette generator for my-rice.
set -Eeuo pipefail
IFS=$'\n\t'

usage() {
    printf 'Usage: %s IMAGE [OUTPUT_PREFIX] [auto|light|dark]\n' "$0" >&2
    exit 2
}

[[ $# -ge 1 ]] || usage
IMAGE="$(realpath -- "$1")"
[[ -f "$IMAGE" ]] || { echo "Wallpaper not found: $IMAGE" >&2; exit 1; }
command -v magick >/dev/null 2>&1 || { echo "ImageMagick (magick) is required." >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "python3 is required." >&2; exit 1; }

OUTPUT_PREFIX="${2:-}"
if [[ -z "$OUTPUT_PREFIX" ]]; then
    OUTPUT_PREFIX="${XDG_CACHE_HOME:-$HOME/.cache}/my-rice/wallpaper"
fi
OUTPUT_DIR="$(dirname "$OUTPUT_PREFIX")"
mkdir -p "$OUTPUT_DIR"

mapfile -t RANKED < <(
    magick "${IMAGE}[0]" -resize '256x256>' -alpha off +repage \
        -depth 8 -fuzz 70% +dither -kmeans 4 -depth 8 \
        -format '%c' histogram:info: |
        sed -n 's/^[[:space:]]*\([0-9][0-9]*\):.*#\([0-9A-Fa-f]\{6\}\).*/\1,\2/p' |
        sort -rn -t, -k1,1 |
        cut -d, -f2
)

if [[ -z "${RANKED[0]:-}" ]]; then
    echo "Could not extract colors from: $IMAGE" >&2
    exit 1
fi

MODE_OVERRIDE="${3:-auto}"
case "$MODE_OVERRIDE" in
    dark)
        MODE="dark"
        mapfile -t COLORS < <(printf '%s\n' "${RANKED[@]:0:4}" | sort)
        ;;
    light)
        MODE="light"
        mapfile -t COLORS < <(printf '%s\n' "${RANKED[@]:0:4}" | sort -r)
        ;;
    auto)
        MEAN="$(magick "${IMAGE}[0]" -resize '1x1!' -alpha off -colorspace Gray -format '%[fx:mean]' info:)"
        if awk -v value="$MEAN" 'BEGIN { exit !(value < 0.5) }'; then
            MODE="dark"
            mapfile -t COLORS < <(printf '%s\n' "${RANKED[@]:0:4}" | sort)
        else
            MODE="light"
            mapfile -t COLORS < <(printf '%s\n' "${RANKED[@]:0:4}" | sort -r)
        fi
        ;;
    *)
        echo "Invalid mode '$MODE_OVERRIDE'; expected auto, light or dark." >&2
        exit 2
        ;;
esac

while ((${#COLORS[@]} < 4)); do
    COLORS+=("${COLORS[-1]}")
done

PRY1="${COLORS[0]^^}"
PRY2="${COLORS[1]^^}"
PRY3="${COLORS[2]^^}"
PRY4="${COLORS[3]^^}"

# Match Wallbash's default curve: deeper accents for dark walls, softer for light walls.
mapfile -t ACCENTS < <(
    python3 - "$PRY4" "$MODE" <<'PY'
import colorsys
import sys

hex_color, mode = sys.argv[1:3]
red, green, blue = (int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4))
hue, original_saturation, _ = colorsys.rgb_to_hsv(red, green, blue)

if original_saturation < 0.12:
    saturation_values = (0.0, 0.0)
else:
    saturation_values = (0.50, 0.46) if mode == "dark" else (0.20, 0.29)

brightness_values = (0.32, 0.42) if mode == "dark" else (1.00, 0.94)

for brightness, saturation in zip(brightness_values, saturation_values):
    rgb = colorsys.hsv_to_rgb(hue, saturation, brightness)
    print("".join(f"{round(channel * 255):02X}" for channel in rgb))
PY
)

if ((${#ACCENTS[@]} != 2)); then
    echo "Failed to generate accent colors." >&2
    exit 1
fi

OUTPUT_FILE="${OUTPUT_PREFIX}.dcol"
TEMP_FILE="${OUTPUT_FILE}.tmp"

cat > "$TEMP_FILE" <<EOF
dcol_mode="$MODE"
dcol_pry1="$PRY1"
dcol_pry2="$PRY2"
dcol_pry3="$PRY3"
dcol_pry4="$PRY4"
dcol_4xa1="${ACCENTS[0]}"
dcol_4xa2="${ACCENTS[1]}"
EOF

mv -f "$TEMP_FILE" "$OUTPUT_FILE"
printf '%s\n' "$OUTPUT_FILE"
