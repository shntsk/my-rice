#!/usr/bin/env bash
set -euo pipefail
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_DATA_HOME="$tmp/data" XDG_DATA_DIRS="$tmp/data"
export WAYLAND_DISPLAY=wayland-test NIRI_SOCKET="$tmp/niri.sock" PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$XDG_DATA_HOME/applications"

# The service must start after importing the display. Recovery must bypass Amane IPC.
cat > "$tmp/bin/systemctl" <<'SH'
#!/bin/sh
echo "$@" >> "$HOME/calls"
SH
chmod +x "$tmp/bin/systemctl"
bash scripts/session-init.sh
sed -n '1p' "$tmp/calls" | grep -q '^--user import-environment .*WAYLAND_DISPLAY .*NIRI_SOCKET'
test "$(sed -n '2p' "$tmp/calls")" = '--user start my-rice-suzuha.service'
: > "$tmp/calls"
bash scripts/session-init.sh --restart-suzuha
test "$(wc -l < "$tmp/calls")" -eq 3
test "$(sed -n '2p' "$tmp/calls")" = '--user reset-failed my-rice-suzuha.service'
test "$(sed -n '3p' "$tmp/calls")" = '--user restart my-rice-suzuha.service'
grep -Fq '"--restart-suzuha"' config/niri/keybinds.kdl
test "$(grep -Fc 'repeat=false cooldown-ms=300 { fullscreen-window; }' config/niri/keybinds.kdl)" = 2

# No real package installation or changes to the user's MIME database.
skip() { :; }
die() { exit 1; }
warn() { exit 1; }
paru() {
    test "$*" = '-S --needed --noconfirm helium-browser-bin'
    ln -s /bin/true "$tmp/bin/helium"
}
xdg-mime() { echo "$@" > "$tmp/mime"; }
touch "$XDG_DATA_HOME/applications/helium.desktop"
ln -s /bin/true "$tmp/bin/helium-browser"
source scripts/configure-helium.sh
test "$HELIUM_BIN" = "$tmp/bin/helium-browser"
test ! -e "$tmp/bin/helium"
test "$(<"$tmp/mime")" = 'default helium.desktop x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml'
rm "$tmp/bin/helium-browser"
source scripts/configure-helium.sh
test "$HELIUM_BIN" = "$tmp/bin/helium"
grep -Fq 'Open browser: Helium" { spawn "@HELIUM_BIN@"; }' config/niri/keybinds.kdl
