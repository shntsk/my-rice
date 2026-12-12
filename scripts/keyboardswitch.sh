#!/usr/bin/env bash
set -Eeuo pipefail

niri msg action switch-layout next
layout="$(niri msg keyboard-layouts | sed -n 's/^ *\\* [0-9][0-9]* //p' | head -n1)"
[[ -n "$layout" ]] || layout="Keyboard layout changed"
notify-send -a "my-rice-keyboard" -t 900 "Keyboard layout" "$layout"
