#!/usr/bin/env bash
set -Eeuo pipefail

# Only Niri starts this unit. A user manager may outlive the previous display.
variables=(WAYLAND_DISPLAY XDG_RUNTIME_DIR)
for name in DISPLAY NIRI_SOCKET XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_CACHE_HOME \
            XDG_DATA_DIRS XDG_SESSION_ID QT_QPA_PLATFORMTHEME BROWSER PATH; do
    [[ -n "${!name:-}" ]] && variables+=("$name")
done

if [[ -n "${WAYLAND_DISPLAY:-}" ]] && systemctl --user import-environment "${variables[@]}"; then
    if [[ "${1:-}" == --restart-suzuha ]]; then
        # A deliberate retry should work even after the automatic restart limit.
        systemctl --user reset-failed my-rice-suzuha.service || true
        exec systemctl --user restart my-rice-suzuha.service
    fi
    systemctl --user start my-rice-suzuha.service ||
        printf '[suzuha] Consulte journalctl --user -u my-rice-suzuha.service -b\n' >&2
else
    printf '[suzuha] Não foi possível importar a sessão Wayland.\n' >&2
    [[ "${1:-}" != --restart-suzuha ]] || exit 1
fi

# Reapply GTK4 and Thunar preferences now that the graphical session bus is available.
if [[ -x "$HOME/.local/bin/my-rice-icon-theme.sh" ]]; then
    "$HOME/.local/bin/my-rice-icon-theme.sh" || true
fi

systemctl --user restart my-rice-wallbash.service 2>/dev/null || true
if ! systemctl --user start rsclipd.service rsclip-ui.service; then
    printf '[rsclip] Não foi possível iniciar os serviços. Estado atual:\n' >&2
    systemctl --user --no-pager --full status rsclipd.service rsclip-ui.service >&2 || true
fi
"$HOME/.local/bin/wallbash-sync.sh" >/dev/null 2>&1 || true

if ! systemctl --user start swayosd.service; then
    printf '[swayosd] Não foi possível iniciar o OSD. Estado atual:\n' >&2
    systemctl --user --no-pager --full status swayosd.service >&2 || true
fi
