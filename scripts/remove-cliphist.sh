#!/usr/bin/env bash
set -Eeuo pipefail

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user disable --now my-rice-cliphist.service 2>/dev/null || true
fi

rm -f "$HOME/.config/systemd/user/my-rice-cliphist.service"
rm -f "$HOME/.local/bin/cliphist.sh"
rm -f "$HOME/.local/bin/cliphist-watch.sh"

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload 2>/dev/null || true
fi

if command -v pacman >/dev/null 2>&1 && pacman -Qq cliphist >/dev/null 2>&1; then
    sudo pacman -R --noconfirm cliphist
    printf '[my-rice] Pacote cliphist removido.\n'
else
    printf '[my-rice] Pacote cliphist não está instalado.\n'
fi

printf '[my-rice] Serviço e scripts antigos removidos. O cache antigo foi preservado.\n'
