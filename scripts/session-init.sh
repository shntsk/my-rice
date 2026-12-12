#!/usr/bin/env bash
set -Eeuo pipefail

# Export Niri's socket into the user service manager so wallpaper changes can reload KDL.
variables=(WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE)
[[ -n "${NIRI_SOCKET:-}" ]] && variables+=(NIRI_SOCKET)
systemctl --user import-environment "${variables[@]}" 2>/dev/null || true

systemctl --user restart my-rice-wallbash.service 2>/dev/null || true
"$HOME/.local/bin/wallbash-sync.sh" >/dev/null 2>&1 || true
