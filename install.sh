#!/usr/bin/env bash
# CachyOS Minimal -> Niri + Ly + Amane + Suzuha + Intel graphics + paru + Brave
# Run as your normal user from a TTY: bash install.sh
# Requests sudo once and refreshes the sudo timestamp during installation.

set -Eeuo pipefail
IFS=
readonly SUZUHA_REPO="https://github.com/MystiaFin/suzuha.git"
readonly AMANE_REPO="https://github.com/MystiaFin/amane.git"
readonly AMANE_BRANCH="dev" # Suzuha uses AudioApp from Amane dev.
readonly STAMP="$(date +%Y%m%d-%H%M%S)"
readonly BACKUP_ROOT="$HOME/.local/share/my-rice-backup/$STAMP"
readonly SRC_ROOT="$HOME/src"
readonly AMANE_SRC="$SRC_ROOT/amane"
readonly AMANE_CONFIG="$HOME/.config/amane"
readonly NIRI_CONFIG="$HOME/.config/niri/config.kdl"

SUDO_KEEPALIVE_PID=""

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[AVISO]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERRO]\033[0m %s\n' "$*" >&2; exit 1; }

cleanup() {
    if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
        wait "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'die "Falha na linha $LINENO. Consulte a mensagem acima."' ERR

backup_path() {
    local target="$1"
    [[ -e "$target" || -L "$target" ]] || return 0
    local rel="${target#"$HOME"/}"
    mkdir -p "$BACKUP_ROOT/$(dirname "$rel")"
    mv "$target" "$BACKUP_ROOT/$rel"
    warn "Backup de $target salvo em $BACKUP_ROOT/$rel"
}

[[ "$(id -u)" -ne 0 ]] || die "Execute como usuario normal, nao como root."
command -v pacman >/dev/null 2>&1 || die "pacman nao encontrado."
[[ -r /etc/os-release ]] || die "Nao foi possivel identificar o sistema."
# shellcheck disable=SC1091
source /etc/os-release
case "${ID:-}" in
    cachyos|arch) ;;
    *)
        [[ " ${ID_LIKE:-} " == *" arch "* ]] || die "Este instalador requer CachyOS ou Arch Linux."
        ;;
esac

cat <<'BANNER'

========================================================
 CachyOS Minimal | Niri | Ly | Amane | Suzuha
 Intel graphics | paru | Brave Browser
========================================================

O instalador:
 - instala compositor, drivers, audio, rede e ferramentas;
 - compila Amane e instala a configuracao Suzuha;
 - instala paru e Brave pelo AUR;
 - cria backup antes de substituir configuracoes;
 - usa Ly no TTY2 e deixa o TTY1 livre para recuperacao.

Nao instala QML, Quickshell, Waybar, Noctalia ou SDDM.
========================================================

BANNER

read -r -p "Continuar? [s/N] " answer
[[ "$answer" =~ ^[sS]([iI][mM])?$ ]] || { say "Cancelado."; exit 0; }

say "Autenticacao sudo (uma vez)"
sudo -v
(
    while true; do
        sudo -n -v 2>/dev/null || exit
        sleep 45
    done
) &
SUDO_KEEPALIVE_PID=$!
ok "Sudo autenticado; mantendo a sessao durante a instalacao."

say "Atualizando o sistema"
sudo pacman -Syu --needed --noconfirm

say "Instalando pacotes principais"
sudo pacman -S --needed --noconfirm \
    base-devel git curl wget ca-certificates \
    rust pkgconf gcc cmake \
    niri ly alacritty kitty \
    mesa lib32-mesa vulkan-intel lib32-vulkan-intel \
    intel-media-driver libva-utils linux-firmware \
    wayland libxkbcommon fontconfig freetype2 expat \
    vulkan-icd-loader libpulse pam \
    pipewire pipewire-audio pipewire-pulse wireplumber \
    networkmanager bluez bluez-utils \
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome \
    polkit polkit-gnome gnome-keyring \
    ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols \
    noto-fonts noto-fonts-emoji \
    brightnessctl playerctl wl-clipboard grim slurp \
    thunar fastfetch btop pavucontrol mpv \
    cava ffmpeg imagemagick dconf tmux libnotify wf-recorder \
    jq ripgrep unzip zip 7zip pciutils

say "Detectando hardware grafico"
GPU_INFO="$(lspci 2>/dev/null | grep -Ei 'VGA compatible controller|3D controller|Display controller' || true)"
printf '%s\n' "$GPU_INFO"
if grep -qi Intel <<<"$GPU_INFO"; then
    ok "Intel detectada: Mesa + Vulkan Intel + VA-API Intel instalados."
elif grep -Eqi 'AMD|Advanced Micro Devices' <<<"$GPU_INFO"; then
    warn "GPU AMD detectada. Instale vulkan-radeon e lib32-vulkan-radeon conforme o modelo."
elif grep -qi NVIDIA <<<"$GPU_INFO"; then
    warn "GPU NVIDIA detectada. Use chwd para selecionar o driver correspondente ao seu modelo."
else
    warn "GPU nao identificada automaticamente."
fi

say "Ativando servicos de rede, Bluetooth e audio"
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service
systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service || \
    warn "Audio sera ativado no proximo login."

say "Instalando paru"
mkdir -p "$SRC_ROOT" "$HOME/.local/bin"
if ! command -v paru >/dev/null 2>&1 && [[ ! -x "$HOME/.local/bin/paru" ]]; then
    tmpdir="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmpdir/paru-bin"
    (
        cd "$tmpdir/paru-bin"
        makepkg -si --noconfirm
    )
    rm -rf "$tmpdir"
fi
PARU_BIN="$(command -v paru || true)"
[[ -n "$PARU_BIN" ]] || die "paru nao foi instalado."
ok "paru instalado: $PARU_BIN"

say "Instalando Brave Browser"
"$PARU_BIN" -S --needed --noconfirm brave-bin
ok "Brave instalado."

say "Instalando xwayland-satellite"
"$PARU_BIN" -S --needed --noconfirm xwayland-satellite || \
    warn "xwayland-satellite nao foi instalado. Aplicativos XWayland podem precisar dele."

say "Instalando Amane (branch dev, necessaria para o Suzuha)"
mkdir -p "$SRC_ROOT"
if [[ -e "$AMANE_SRC" && ! -d "$AMANE_SRC/.git" ]]; then
    backup_path "$AMANE_SRC"
fi
if [[ -d "$AMANE_SRC/.git" ]]; then
    git -C "$AMANE_SRC" fetch origin "$AMANE_BRANCH"
    if git -C "$AMANE_SRC" show-ref --verify --quiet "refs/heads/$AMANE_BRANCH"; then
        git -C "$AMANE_SRC" switch "$AMANE_BRANCH"
    else
        git -C "$AMANE_SRC" switch --track -c "$AMANE_BRANCH" "origin/$AMANE_BRANCH"
    fi
    git -C "$AMANE_SRC" pull --ff-only origin "$AMANE_BRANCH"
else
    git clone --branch "$AMANE_BRANCH" --single-branch "$AMANE_REPO" "$AMANE_SRC"
fi
(
    cd "$AMANE_SRC"
    # The Amane CLI embeds its library; --force replaces the previously installed binary.
    cargo install --path cli --force
)
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"
command -v amane >/dev/null 2>&1 || die "Comando amane nao encontrado depois da compilacao."
ok "Amane instalado da branch $AMANE_BRANCH."

say "Instalando fontes do Suzuha"
FONT_DIR="$HOME/.local/share/fonts"
mkdir -p "$FONT_DIR"
curl -fL --retry 3 \
    https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-Regular.ttf \
    -o "$FONT_DIR/Poppins-Regular.ttf"
curl -fL --retry 3 \
    https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-Medium.ttf \
    -o "$FONT_DIR/Poppins-Medium.ttf"
curl -fL --retry 3 \
    https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-SemiBold.ttf \
    -o "$FONT_DIR/Poppins-SemiBold.ttf"
curl -fL --retry 3 \
    https://cdn.jsdelivr.net/npm/@mdi/font@7.4.47/fonts/materialdesignicons-webfont.ttf \
    -o "$FONT_DIR/materialdesignicons-webfont.ttf"
fc-cache -f "$FONT_DIR"
ok "Fontes instaladas."

say "Baixando e compilando Suzuha"
mkdir -p "$HOME/.config"
if [[ -e "$AMANE_CONFIG" ]]; then
    if [[ -d "$AMANE_CONFIG/.git" ]]; then
        git -C "$AMANE_CONFIG" pull --ff-only
    else
        backup_path "$AMANE_CONFIG"
        git clone "$SUZUHA_REPO" "$AMANE_CONFIG"
    fi
else
    git clone "$SUZUHA_REPO" "$AMANE_CONFIG"
fi
(
    cd "$AMANE_CONFIG"
    amane compile
)
mkdir -p "$HOME/Pictures/Wallpapers"
ok "Suzuha compilado em $AMANE_CONFIG."

say "Configurando portal do desktop"
PORTAL_CONFIG="$HOME/.config/xdg-desktop-portal/niri-portals.conf"
mkdir -p "$(dirname "$PORTAL_CONFIG")"
if [[ ! -e "$PORTAL_CONFIG" ]]; then
    cat > "$PORTAL_CONFIG" <<'EOF_PORTAL'
[preferred]
default=gtk
org.freedesktop.impl.portal.FileChooser=gtk
org.freedesktop.impl.portal.ScreenCast=gnome
org.freedesktop.impl.portal.RemoteDesktop=gnome
EOF_PORTAL
fi

say "Configurando Niri"
mkdir -p "$(dirname "$NIRI_CONFIG")"
if [[ -e "$NIRI_CONFIG" ]]; then
    backup_path "$NIRI_CONFIG"
fi
cat > "$NIRI_CONFIG" <<EOF_NIRI
// Gerado pelo instalador my-rice para CachyOS.
spawn-at-startup "amane" "run"
spawn-at-startup "xwayland-satellite"
spawn-at-startup "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"

binds {
    Mod+Return { spawn "kitty"; }
    Mod+Q { close-window; }
    Mod+Shift+E { quit; }

    Mod+Space { spawn "amane" "ipc" "call" "launcher" "toggle"; }
    Mod+Shift+W { spawn "amane" "ipc" "call" "wallpaper" "toggle"; }
    Mod+Alt+C { spawn "amane" "ipc" "call" "control" "toggle"; }
    Mod+Alt+U { spawn "amane" "ipc" "call" "utility" "toggle"; }
    Mod+L { spawn "amane" "ipc" "call" "lock"; }

    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+5 { focus-workspace 5; }
    Mod+6 { focus-workspace 6; }
    Mod+7 { focus-workspace 7; }
    Mod+8 { focus-workspace 8; }
    Mod+9 { focus-workspace 9; }

    XF86AudioRaiseVolume { spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%+"; }
    XF86AudioLowerVolume { spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%-"; }
    XF86AudioMute { spawn "wpctl" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle"; }
    XF86AudioMicMute { spawn "wpctl" "set-mute" "@DEFAULT_AUDIO_SOURCE@" "toggle"; }
    XF86MonBrightnessUp { spawn "brightnessctl" "set" "+5%"; }
    XF86MonBrightnessDown { spawn "brightnessctl" "set" "5%-"; }
    Print { spawn "sh" "-c" "grim -g \"\$(slurp)\" - | wl-copy"; }
}

// Suzuha's wallpaper uses the background layer with namespace "wallpaper".
// Niri needs this rule to render it in the Overview backdrop.
layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF_NIRI

if ! niri validate; then
    die "Configuracao Niri invalida. Ly nao sera habilitado; use TTY1 para corrigir."
fi
ok "Configuracao Niri validada."

say "Configurando Ly no TTY2"
if systemctl list-unit-files 'ly@.service' --no-legend | grep -q 'ly@.service'; then
    sudo systemctl disable getty@tty2.service 2>/dev/null || true
    sudo systemctl enable ly@tty2.service
elif systemctl list-unit-files 'ly.service' --no-legend | grep -q '^ly.service'; then
    sudo systemctl disable getty@tty1.service 2>/dev/null || true
    sudo systemctl enable ly.service
    warn "Ly configurado como servico geral; confirme o TTY padrao do pacote."
else
    warn "Unidade systemd do Ly nao encontrada. Veja: systemctl list-unit-files 'ly*'."
fi

say "Configurando Brave como navegador padrao"
if command -v xdg-settings >/dev/null 2>&1; then
    xdg-settings set default-web-browser brave-browser.desktop 2>/dev/null || true
fi

say "Verificacao final"
printf '\nGPU:\n%s\n' "$GPU_INFO"
printf '\nFontes:\n'
fc-match Poppins | head -n 1
fc-match 'JetBrainsMono Nerd Font' | head -n 1
fc-match 'Symbols Nerd Font' | head -n 1
fc-match 'Material Design Icons' | head -n 1
printf '\nVersoes:\n'
niri --version || true
amane --help | head -n 2 || true
paru --version || true

cat <<EOF_DONE

========================================================
INSTALACAO CONCLUIDA

Reinicie: sudo reboot
Login: Ly (TTY2, se a unidade ly@tty2 existir)
Recuperacao: TTY1

Atalhos:
  Mod+Enter       Terminal
  Mod+Space       Launcher
  Mod+Alt+C       Control Center
  Mod+Alt+U       Utility
  Mod+Shift+W     Wallpapers
  Mod+L           Bloquear sessao

Backup: $BACKUP_ROOT
Niri:   $NIRI_CONFIG
Suzuha: $AMANE_CONFIG
========================================================
EOF_DONE
\n\t'

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

readonly SUZUHA_REPO="https://github.com/MystiaFin/suzuha.git"
readonly AMANE_REPO="https://github.com/MystiaFin/amane.git"
readonly AMANE_BRANCH="dev" # Suzuha uses AudioApp from Amane dev.
readonly STAMP="$(date +%Y%m%d-%H%M%S)"
readonly BACKUP_ROOT="$HOME/.local/share/my-rice-backup/$STAMP"
readonly SRC_ROOT="$HOME/src"
readonly AMANE_SRC="$SRC_ROOT/amane"
readonly AMANE_CONFIG="$HOME/.config/amane"
readonly NIRI_CONFIG="$HOME/.config/niri/config.kdl"

SUDO_KEEPALIVE_PID=""

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[AVISO]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERRO]\033[0m %s\n' "$*" >&2; exit 1; }

cleanup() {
    if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
        wait "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'die "Falha na linha $LINENO. Consulte a mensagem acima."' ERR

backup_path() {
    local target="$1"
    [[ -e "$target" || -L "$target" ]] || return 0
    local rel="${target#"$HOME"/}"
    mkdir -p "$BACKUP_ROOT/$(dirname "$rel")"
    mv "$target" "$BACKUP_ROOT/$rel"
    warn "Backup de $target salvo em $BACKUP_ROOT/$rel"
}

[[ "$(id -u)" -ne 0 ]] || die "Execute como usuario normal, nao como root."
command -v pacman >/dev/null 2>&1 || die "pacman nao encontrado."
[[ -r /etc/os-release ]] || die "Nao foi possivel identificar o sistema."
# shellcheck disable=SC1091
source /etc/os-release
case "${ID:-}" in
    cachyos|arch) ;;
    *)
        [[ " ${ID_LIKE:-} " == *" arch "* ]] || die "Este instalador requer CachyOS ou Arch Linux."
        ;;
esac

cat <<'BANNER'

========================================================
 CachyOS Minimal | Niri | Ly | Amane | Suzuha
 Intel graphics | paru | Brave Browser
========================================================

O instalador:
 - instala compositor, drivers, audio, rede e ferramentas;
 - compila Amane e instala a configuracao Suzuha;
 - instala paru e Brave pelo AUR;
 - cria backup antes de substituir configuracoes;
 - usa Ly no TTY2 e deixa o TTY1 livre para recuperacao.

Nao instala QML, Quickshell, Waybar, Noctalia ou SDDM.
========================================================

BANNER

read -r -p "Continuar? [s/N] " answer
[[ "$answer" =~ ^[sS]([iI][mM])?$ ]] || { say "Cancelado."; exit 0; }

say "Autenticacao sudo (uma vez)"
sudo -v
(
    while true; do
        sudo -n -v 2>/dev/null || exit
        sleep 45
    done
) &
SUDO_KEEPALIVE_PID=$!
ok "Sudo autenticado; mantendo a sessao durante a instalacao."

say "Atualizando o sistema"
sudo pacman -Syu --needed --noconfirm

say "Instalando pacotes principais"
sudo pacman -S --needed --noconfirm \
    base-devel git curl wget ca-certificates \
    rust pkgconf gcc cmake \
    niri ly alacritty kitty \
    mesa lib32-mesa vulkan-intel lib32-vulkan-intel \
    intel-media-driver libva-utils linux-firmware \
    wayland libxkbcommon fontconfig freetype2 expat \
    vulkan-icd-loader libpulse pam \
    pipewire pipewire-audio pipewire-pulse wireplumber \
    networkmanager bluez bluez-utils \
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome \
    polkit polkit-gnome gnome-keyring \
    ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols \
    noto-fonts noto-fonts-emoji \
    brightnessctl playerctl wl-clipboard grim slurp \
    thunar fastfetch btop pavucontrol mpv \
    cava ffmpeg imagemagick dconf tmux libnotify wf-recorder \
    jq ripgrep unzip zip 7zip pciutils

say "Detectando hardware grafico"
GPU_INFO="$(lspci 2>/dev/null | grep -Ei 'VGA compatible controller|3D controller|Display controller' || true)"
printf '%s\n' "$GPU_INFO"
if grep -qi Intel <<<"$GPU_INFO"; then
    ok "Intel detectada: Mesa + Vulkan Intel + VA-API Intel instalados."
elif grep -Eqi 'AMD|Advanced Micro Devices' <<<"$GPU_INFO"; then
    warn "GPU AMD detectada. Instale vulkan-radeon e lib32-vulkan-radeon conforme o modelo."
elif grep -qi NVIDIA <<<"$GPU_INFO"; then
    warn "GPU NVIDIA detectada. Use chwd para selecionar o driver correspondente ao seu modelo."
else
    warn "GPU nao identificada automaticamente."
fi

say "Ativando servicos de rede, Bluetooth e audio"
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service
systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service || \
    warn "Audio sera ativado no proximo login."

say "Instalando paru"
mkdir -p "$SRC_ROOT" "$HOME/.local/bin"
if ! command -v paru >/dev/null 2>&1 && [[ ! -x "$HOME/.local/bin/paru" ]]; then
    tmpdir="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmpdir/paru-bin"
    (
        cd "$tmpdir/paru-bin"
        makepkg -si --noconfirm
    )
    rm -rf "$tmpdir"
fi
PARU_BIN="$(command -v paru || true)"
[[ -n "$PARU_BIN" ]] || die "paru nao foi instalado."
ok "paru instalado: $PARU_BIN"

say "Instalando Brave Browser"
"$PARU_BIN" -S --needed --noconfirm brave-bin
ok "Brave instalado."

say "Instalando xwayland-satellite"
"$PARU_BIN" -S --needed --noconfirm xwayland-satellite || \
    warn "xwayland-satellite nao foi instalado. Aplicativos XWayland podem precisar dele."

say "Instalando Amane (branch dev, necessaria para o Suzuha)"
mkdir -p "$SRC_ROOT"
if [[ -e "$AMANE_SRC" && ! -d "$AMANE_SRC/.git" ]]; then
    backup_path "$AMANE_SRC"
fi
if [[ -d "$AMANE_SRC/.git" ]]; then
    git -C "$AMANE_SRC" fetch origin "$AMANE_BRANCH"
    if git -C "$AMANE_SRC" show-ref --verify --quiet "refs/heads/$AMANE_BRANCH"; then
        git -C "$AMANE_SRC" switch "$AMANE_BRANCH"
    else
        git -C "$AMANE_SRC" switch --track -c "$AMANE_BRANCH" "origin/$AMANE_BRANCH"
    fi
    git -C "$AMANE_SRC" pull --ff-only origin "$AMANE_BRANCH"
else
    git clone --branch "$AMANE_BRANCH" --single-branch "$AMANE_REPO" "$AMANE_SRC"
fi
(
    cd "$AMANE_SRC"
    # The Amane CLI embeds its library; --force replaces the previously installed binary.
    cargo install --path cli --force
)
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"
command -v amane >/dev/null 2>&1 || die "Comando amane nao encontrado depois da compilacao."
ok "Amane instalado da branch $AMANE_BRANCH."

say "Instalando fontes do Suzuha"
FONT_DIR="$HOME/.local/share/fonts"
mkdir -p "$FONT_DIR"
curl -fL --retry 3 \
    https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-Regular.ttf \
    -o "$FONT_DIR/Poppins-Regular.ttf"
curl -fL --retry 3 \
    https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-Medium.ttf \
    -o "$FONT_DIR/Poppins-Medium.ttf"
curl -fL --retry 3 \
    https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-SemiBold.ttf \
    -o "$FONT_DIR/Poppins-SemiBold.ttf"
curl -fL --retry 3 \
    https://cdn.jsdelivr.net/npm/@mdi/font@7.4.47/fonts/materialdesignicons-webfont.ttf \
    -o "$FONT_DIR/materialdesignicons-webfont.ttf"
fc-cache -f "$FONT_DIR"
ok "Fontes instaladas."

say "Baixando e compilando Suzuha"
mkdir -p "$HOME/.config"
if [[ -e "$AMANE_CONFIG" ]]; then
    if [[ -d "$AMANE_CONFIG/.git" ]]; then
        git -C "$AMANE_CONFIG" pull --ff-only
    else
        backup_path "$AMANE_CONFIG"
        git clone "$SUZUHA_REPO" "$AMANE_CONFIG"
    fi
else
    git clone "$SUZUHA_REPO" "$AMANE_CONFIG"
fi
(
    cd "$AMANE_CONFIG"
    amane compile
)
mkdir -p "$HOME/Pictures/Wallpapers"
ok "Suzuha compilado em $AMANE_CONFIG."

say "Configurando portal do desktop"
PORTAL_CONFIG="$HOME/.config/xdg-desktop-portal/niri-portals.conf"
mkdir -p "$(dirname "$PORTAL_CONFIG")"
if [[ ! -e "$PORTAL_CONFIG" ]]; then
    cat > "$PORTAL_CONFIG" <<'EOF_PORTAL'
[preferred]
default=gtk
org.freedesktop.impl.portal.FileChooser=gtk
org.freedesktop.impl.portal.ScreenCast=gnome
org.freedesktop.impl.portal.RemoteDesktop=gnome
EOF_PORTAL
fi

say "Configurando Niri"
mkdir -p "$(dirname "$NIRI_CONFIG")"
if [[ -e "$NIRI_CONFIG" ]]; then
    backup_path "$NIRI_CONFIG"
fi
cat > "$NIRI_CONFIG" <<EOF_NIRI
// Gerado pelo instalador my-rice para CachyOS.
spawn-at-startup "amane" "run"
spawn-at-startup "xwayland-satellite"
spawn-at-startup "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"

binds {
    Mod+Return { spawn "kitty"; }
    Mod+Q { close-window; }
    Mod+Shift+E { quit; }

    Mod+Space { spawn "amane" "ipc" "call" "launcher" "toggle"; }
    Mod+Shift+W { spawn "amane" "ipc" "call" "wallpaper" "toggle"; }
    Mod+Alt+C { spawn "amane" "ipc" "call" "control" "toggle"; }
    Mod+Alt+U { spawn "amane" "ipc" "call" "utility" "toggle"; }
    Mod+L { spawn "amane" "ipc" "call" "lock"; }

    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+5 { focus-workspace 5; }
    Mod+6 { focus-workspace 6; }
    Mod+7 { focus-workspace 7; }
    Mod+8 { focus-workspace 8; }
    Mod+9 { focus-workspace 9; }

    XF86AudioRaiseVolume { spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%+"; }
    XF86AudioLowerVolume { spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%-"; }
    XF86AudioMute { spawn "wpctl" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle"; }
    XF86AudioMicMute { spawn "wpctl" "set-mute" "@DEFAULT_AUDIO_SOURCE@" "toggle"; }
    XF86MonBrightnessUp { spawn "brightnessctl" "set" "+5%"; }
    XF86MonBrightnessDown { spawn "brightnessctl" "set" "5%-"; }
    Print { spawn "sh" "-c" "grim -g \"\$(slurp)\" - | wl-copy"; }
}

// Suzuha's wallpaper uses the background layer with namespace "wallpaper".
// Niri needs this rule to render it in the Overview backdrop.
layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF_NIRI

if ! niri validate; then
    die "Configuracao Niri invalida. Ly nao sera habilitado; use TTY1 para corrigir."
fi
ok "Configuracao Niri validada."

say "Configurando Ly no TTY2"
if systemctl list-unit-files 'ly@.service' --no-legend | grep -q 'ly@.service'; then
    sudo systemctl disable getty@tty2.service 2>/dev/null || true
    sudo systemctl enable ly@tty2.service
elif systemctl list-unit-files 'ly.service' --no-legend | grep -q '^ly.service'; then
    sudo systemctl disable getty@tty1.service 2>/dev/null || true
    sudo systemctl enable ly.service
    warn "Ly configurado como servico geral; confirme o TTY padrao do pacote."
else
    warn "Unidade systemd do Ly nao encontrada. Veja: systemctl list-unit-files 'ly*'."
fi

say "Configurando Brave como navegador padrao"
if command -v xdg-settings >/dev/null 2>&1; then
    xdg-settings set default-web-browser brave-browser.desktop 2>/dev/null || true
fi

say "Verificacao final"
printf '\nGPU:\n%s\n' "$GPU_INFO"
printf '\nFontes:\n'
fc-match Poppins | head -n 1
fc-match 'JetBrainsMono Nerd Font' | head -n 1
fc-match 'Symbols Nerd Font' | head -n 1
fc-match 'Material Design Icons' | head -n 1
printf '\nVersoes:\n'
niri --version || true
amane --help | head -n 2 || true
paru --version || true

cat <<EOF_DONE

========================================================
INSTALACAO CONCLUIDA

Reinicie: sudo reboot
Login: Ly (TTY2, se a unidade ly@tty2 existir)
Recuperacao: TTY1

Atalhos:
  Mod+Enter       Terminal
  Mod+Space       Launcher
  Mod+Alt+C       Control Center
  Mod+Alt+U       Utility
  Mod+Shift+W     Wallpapers
  Mod+L           Bloquear sessao

Backup: $BACKUP_ROOT
Niri:   $NIRI_CONFIG
Suzuha: $AMANE_CONFIG
========================================================
EOF_DONE
