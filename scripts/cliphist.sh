#!/usr/bin/env bash
# Clipboard history picker: use the current Wallbash accent in Fuzzel.
set -Eeuo pipefail

for cmd in cliphist fuzzel wl-copy notify-send; do
    command -v "$cmd" >/dev/null 2>&1 || {
        printf '[cliphist] Missing command: %s\n' "$cmd" >&2
        exit 1
    }
done

PALETTE="$HOME/.local/state/amane/wallbash-palette"
MODE="dark"
ACCENT="cba6f7"
if [[ -r "$PALETTE" ]]; then
    MODE="$(sed -n 's/^mode=//p' "$PALETTE" | tail -n1)"
    ACCENT="$(sed -n 's/^accent=#\?//p' "$PALETTE" | tail -n1)"
fi
[[ "$MODE" == light ]] || MODE="dark"
[[ "$ACCENT" =~ ^[[:xdigit:]]{6}$ ]] || ACCENT="cba6f7"
ACCENT="${ACCENT,,}"

if ! cliphist list | grep -q .; then
    notify-send "Clipboard history" "Ainda não há itens copiados. O histórico começa a ser preenchido agora."
    exit 0
fi

if [[ "$MODE" == dark ]]; then
    BACKGROUND="181825ff"
    FOREGROUND="cdd6f4ff"
else
    BACKGROUND="f5f1f8ff"
    FOREGROUND="302b38ff"
fi

# Pick readable text for the accent-colored selection row.
SELECTION_TEXT="$(python3 - "$ACCENT" <<'PY'
import sys
value = sys.argv[1]
rgb = [int(value[i:i+2], 16) / 255 for i in (0, 2, 4)]
linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
print("17131f" if luminance > 0.42 else "ffffff")
PY
)"

FUZZEL_ARGS=(
    "--background=$BACKGROUND"
    "--text-color=$FOREGROUND"
    "--prompt-color=$ACCENT"
    "--input-color=$FOREGROUND"
    "--match-color=$ACCENT"
    "--selection-color=${ACCENT}ff"
    "--selection-text-color=${SELECTION_TEXT}ff"
    "--selection-match-color=${SELECTION_TEXT}ff"
    "--border-color=${ACCENT}ff"
    "--border-width=2"
    "--border-radius=12"
    "--width=72"
    "--lines=12"
)

selection="$(cliphist list | fuzzel --dmenu --prompt='Clipboard  ' "${FUZZEL_ARGS[@]}" || true)"
[[ -n "$selection" ]] || exit 0
cliphist decode <<<"$selection" | wl-copy
notify-send -t 1200 "Clipboard" "Item copiado."
