#!/usr/bin/env bash
# Sourced by install.sh. Use the existing native installation when possible.
find_helium() {
    command -v helium || command -v helium-browser
}

if HELIUM_BIN="$(find_helium)"; then
    skip "Helium já está instalado em $HELIUM_BIN."
else
    paru -S --needed --noconfirm helium-browser-bin
    HELIUM_BIN="$(find_helium)" || die "Executável do Helium não encontrado."
fi

# xdg-settings can refuse changes in a TTY with BROWSER set. Register only web types.
helium_desktop() {
    local dir entry
    local -a dirs
    IFS=: read -ra dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" "${dirs[@]}"; do
        for entry in helium.desktop helium-browser.desktop net.imput.helium.desktop; do
            if [[ -f "$dir/applications/$entry" ]]; then
                printf '%s\n' "$entry"
                return 0
            fi
        done
    done
    return 1
}

if desktop="$(helium_desktop)"; then
    xdg-mime default "$desktop" x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml ||
        warn "Não foi possível definir o Helium como navegador padrão."
else
    warn "Arquivo .desktop do Helium ausente. Apenas o atalho e BROWSER serão configurados."
fi
