#!/usr/bin/env bash
set -Eeuo pipefail

# Export Niri's socket into the user service manager so wallpaper changes can reload KDL.
variables=(WAYLAND_DISPLAY XDG_RUNTIME_DIR XDG_CURRENT_DESKTOP XDG_SESSION_TYPE)
[[ -n "${NIRI_SOCKET:-}" ]] && variables+=(NIRI_SOCKET)
systemctl --user import-environment "${variables[@]}" 2>/dev/null || true

# Reapply GTK4 and Thunar preferences now that the graphical session bus is available.
if [[ -x "$HOME/.local/bin/my-rice-icon-theme.sh" ]]; then
    "$HOME/.local/bin/my-rice-icon-theme.sh" || true
fi

systemctl --user restart my-rice-wallbash.service 2>/dev/null || true
if ! systemctl --user restart rsclipd.service; then
    printf '[rsclip] Não foi possível reiniciar o watcher. Estado atual:\n' >&2
    systemctl --user --no-pager --full status rsclipd.service >&2 || true
fi
if ! systemctl --user start rsclip-ui.service; then
    printf '[rsclip] Não foi possível iniciar a interface. Estado atual:\n' >&2
    systemctl --user --no-pager --full status rsclip-ui.service >&2 || true
fi
"$HOME/.local/bin/wallbash-sync.sh" >/dev/null 2>&1 || true

if ! systemctl --user start swayosd.service; then
    printf '[swayosd] Não foi possível iniciar o OSD. Estado atual:\n' >&2
    systemctl --user --no-pager --full status swayosd.service >&2 || true
fi
