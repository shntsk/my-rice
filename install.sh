#!/usr/bin/env bash
# CachyOS Minimal -> Niri + Ly + Amane(dev) + Suzuha + Wallbash + Intel graphics + paru + Brave
# Run from a TTY as your regular user: bash install.sh

set -Eeuo pipefail
IFS=$'\n\t'

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly AMANE_REPO="https://github.com/MystiaFin/amane.git"
readonly SUZUHA_REPO="https://github.com/MystiaFin/suzuha.git"
readonly AMANE_BRANCH="dev"
readonly SUZUHA_BRANCH="main"
readonly WALLBASH_PATCH_VERSION="2"

readonly STAMP="$(date +%Y%m%d-%H%M%S)"
readonly BACKUP_ROOT="$HOME/.local/share/my-rice-backup/$STAMP"
readonly STATE_DIR="$HOME/.local/state/my-rice"
readonly SRC_ROOT="$HOME/src"
readonly AMANE_SRC="$SRC_ROOT/amane"
readonly SUZUHA_SRC="$SRC_ROOT/suzuha"
readonly AMANE_CONFIG="$HOME/.config/amane"
readonly NIRI_CONFIG="$HOME/.config/niri/config.kdl"
readonly NIRI_THEME="$HOME/.config/niri/wallbash.kdl"
readonly AMANE_BIN="$HOME/.cargo/bin/amane"
readonly AMANE_SHELL="${XDG_CACHE_HOME:-$HOME/.cache}/amane/amane-shell"

SUDO_KEEPALIVE_PID=""
TMP_SUZUHA=""

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
skip() { printf '\033[1;34m[SKIP]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[AVISO]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERRO]\033[0m %s\n' "$*" >&2; exit 1; }

cleanup() {
    if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
        wait "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    fi
    if [[ -n "$TMP_SUZUHA" && -d "$TMP_SUZUHA" ]]; then
        rm -rf "$TMP_SUZUHA"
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
    warn "Backup salvo em $BACKUP_ROOT/$rel"
}

require_clean_repo() {
    local repo="$1"
    local description="$2"
    if [[ -n "$(git -C "$repo" status --porcelain)" ]]; then
        die "$description tem alteracoes locais em $repo. Preserve-as antes de atualizar."
    fi
}

[[ "$(id -u)" -ne 0 ]] || die "Execute como usuario normal, nao como root."
command -v pacman >/dev/null 2>&1 || die "pacman nao encontrado."
[[ -r /etc/os-release ]] || die "/etc/os-release nao encontrado."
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
 MY-RICE | CachyOS Minimal
 Niri + Ly + Amane(dev) + Suzuha + Wallbash
 Intel graphics + paru + Brave Browser
========================================================

- Wallbash compartilha as cores do wallpaper entre Niri e Suzuha.
- Focus-ring azul desligado; bordas ativas/inativas seguem o wallpaper.
- Overview do Niri usa a paleta Wallbash.
- Pacotes já instalados serão ignorados (--needed).
- Amane/Suzuha só serão recompilados se houver atualização ou patch novo.
- TTY1 continua livre para recuperação.

Sem QML, Quickshell, Waybar, Noctalia ou SDDM.
========================================================

BANNER

read -r -p "Continuar? [s/N] " answer
[[ "$answer" =~ ^[sS]([iI][mM])?$ ]] || { say "Cancelado."; exit 0; }

mkdir -p "$STATE_DIR" "$SRC_ROOT" "$HOME/.local/bin" "$HOME/.config"

say "Autenticacao sudo (uma vez)"
sudo -v
(
    while true; do
        sudo -n -v 2>/dev/null || exit
        sleep 45
    done
) &
SUDO_KEEPALIVE_PID=$!
ok "Sudo autenticado."

say "Verificando e instalando pacotes"
PACKAGES=(
    base-devel git curl wget ca-certificates
    rust cargo pkgconf gcc cmake python
    niri ly alacritty kitty
    mesa vulkan-intel intel-media-driver libva-utils linux-firmware
    wayland libxkbcommon fontconfig freetype2 expat
    vulkan-icd-loader libpulse pam
    pipewire pipewire-audio pipewire-pulse wireplumber pavucontrol
    networkmanager bluez bluez-utils
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome
    xdg-utils xdg-user-dirs
    polkit polkit-gnome gnome-keyring
    ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols
    noto-fonts noto-fonts-emoji
    brightnessctl playerctl wl-clipboard grim slurp
    thunar fastfetch btop mpv
    cava ffmpeg imagemagick inotify-tools dconf tmux libnotify wf-recorder
    jq ripgrep unzip zip 7zip pciutils
)
sudo pacman -Syu --needed --noconfirm "${PACKAGES[@]}"
ok "Pacotes verificados; os já instalados foram ignorados."

say "Detectando GPU"
GPU_INFO="$(lspci 2>/dev/null | grep -Ei 'VGA compatible controller|3D controller|Display controller' || true)"
printf '%s\n' "$GPU_INFO"
if grep -qi Intel <<<"$GPU_INFO"; then
    ok "Intel detectada: Mesa + Vulkan Intel + VA-API Intel."
elif grep -Eqi 'AMD|Advanced Micro Devices' <<<"$GPU_INFO"; then
    sudo pacman -S --needed --noconfirm vulkan-radeon libva-mesa-driver
elif grep -qi NVIDIA <<<"$GPU_INFO"; then
    warn "GPU NVIDIA detectada. Use chwd do CachyOS para selecionar o driver correto do modelo."
fi

say "Ativando rede, Bluetooth e audio"
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service
systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service || \
    warn "PipeWire será ativado no próximo login."

say "Instalando paru somente se estiver ausente"
if command -v paru >/dev/null 2>&1; then
    skip "paru já está instalado."
else
    TMP_PARU="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$TMP_PARU/paru-bin"
    (
        cd "$TMP_PARU/paru-bin"
        makepkg -si --noconfirm
    )
    rm -rf "$TMP_PARU"
fi
command -v paru >/dev/null 2>&1 || die "paru não foi instalado."

say "Verificando Brave Browser"
if pacman -Q brave-bin >/dev/null 2>&1; then
    skip "Brave já está instalado."
else
    paru -S --needed --noconfirm brave-bin
fi

say "Verificando xwayland-satellite"
if pacman -Q xwayland-satellite >/dev/null 2>&1; then
    skip "xwayland-satellite já está instalado."
else
    paru -S --needed --noconfirm xwayland-satellite
fi

say "Instalando apenas fontes ausentes"
FONT_DIR="$HOME/.local/share/fonts"
mkdir -p "$FONT_DIR"

download_font() {
    local url="$1"
    local destination="$2"
    if [[ -s "$destination" ]]; then
        skip "$(basename "$destination") já existe."
    else
        curl -fL --retry 3 "$url" -o "$destination"
    fi
}

download_font \
    "https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-Regular.ttf" \
    "$FONT_DIR/Poppins-Regular.ttf"
download_font \
    "https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-Medium.ttf" \
    "$FONT_DIR/Poppins-Medium.ttf"
download_font \
    "https://raw.githubusercontent.com/google/fonts/main/ofl/poppins/Poppins-SemiBold.ttf" \
    "$FONT_DIR/Poppins-SemiBold.ttf"
download_font \
    "https://cdn.jsdelivr.net/npm/@mdi/font@7.4.47/fonts/materialdesignicons-webfont.ttf" \
    "$FONT_DIR/materialdesignicons-webfont.ttf"
fc-cache -f "$FONT_DIR"

say "Atualizando Amane na branch dev"
if [[ ! -d "$AMANE_SRC/.git" ]]; then
    [[ ! -e "$AMANE_SRC" ]] || backup_path "$AMANE_SRC"
    git clone --branch "$AMANE_BRANCH" --single-branch "$AMANE_REPO" "$AMANE_SRC"
else
    require_clean_repo "$AMANE_SRC" "Checkout do Amane"
    git -C "$AMANE_SRC" fetch origin "$AMANE_BRANCH"
    if git -C "$AMANE_SRC" show-ref --verify --quiet "refs/heads/$AMANE_BRANCH"; then
        git -C "$AMANE_SRC" switch "$AMANE_BRANCH"
    else
        git -C "$AMANE_SRC" switch --track -c "$AMANE_BRANCH" "origin/$AMANE_BRANCH"
    fi
    git -C "$AMANE_SRC" pull --ff-only origin "$AMANE_BRANCH"
fi

AMANE_LIBRARY_HASH="$(
    git -C "$AMANE_SRC" rev-parse HEAD:src HEAD:Cargo.toml HEAD:Cargo.lock |
        sha256sum | cut -d' ' -f1
)"
AMANE_MARKER="$STATE_DIR/amane-cli.library-hash"
AMANE_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/amane/library"
CACHE_MATCH=0

# Amane unpacks the exact library embedded in its CLI here during amane compile.
# Compare it with the current dev checkout before deciding to rebuild the CLI.
if [[ -d "$AMANE_CACHE/src" && -f "$AMANE_CACHE/Cargo.toml" && -f "$AMANE_CACHE/Cargo.lock" ]]; then
    if cmp -s "$AMANE_SRC/Cargo.toml" "$AMANE_CACHE/Cargo.toml" &&
       cmp -s "$AMANE_SRC/Cargo.lock" "$AMANE_CACHE/Cargo.lock"; then
        CACHE_MATCH=1
        while IFS= read -r -d '' relative; do
            if [[ ! -f "$AMANE_CACHE/$relative" ]] ||
               ! cmp -s "$AMANE_SRC/$relative" "$AMANE_CACHE/$relative"; then
                CACHE_MATCH=0
                break
            fi
        done < <(git -C "$AMANE_SRC" ls-files -z -- src)
    fi
fi

if [[ -x "$AMANE_BIN" && -f "$AMANE_MARKER" && "$(<"$AMANE_MARKER")" == "$AMANE_LIBRARY_HASH" ]]; then
    skip "Biblioteca Amane já corresponde à branch dev atual."
elif [[ -x "$AMANE_BIN" && "$CACHE_MATCH" -eq 1 ]]; then
    printf '%s\n' "$AMANE_LIBRARY_HASH" > "$AMANE_MARKER"
    skip "CLI Amane já contém exatamente o código da branch dev atual."
else
    say "Compilando Amane somente porque a biblioteca mudou ou não pôde ser verificada"
    (
        cd "$AMANE_SRC"
        cargo install --path cli --locked --force
    )
    [[ -x "$AMANE_BIN" ]] || die "Binário Amane não encontrado após a compilação."
    printf '%s\n' "$AMANE_LIBRARY_HASH" > "$AMANE_MARKER"
fi
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"

say "Preparando checkout Suzuha"
# Migrate the previous layout where ~/.config/amane itself was a git clone.
if [[ -d "$AMANE_CONFIG/.git" && ! -e "$SUZUHA_SRC" ]]; then
    OLD_REMOTE="$(git -C "$AMANE_CONFIG" remote get-url origin 2>/dev/null || true)"
    if [[ "$OLD_REMOTE" == *"MystiaFin/suzuha"* ]]; then
        mv "$AMANE_CONFIG" "$SUZUHA_SRC"
        ok "Checkout Suzuha migrado para $SUZUHA_SRC."
    fi
fi

if [[ ! -d "$SUZUHA_SRC/.git" ]]; then
    [[ ! -e "$SUZUHA_SRC" ]] || backup_path "$SUZUHA_SRC"
    git clone --branch "$SUZUHA_BRANCH" --single-branch "$SUZUHA_REPO" "$SUZUHA_SRC"
else
    # Amane writes a generated Cargo.toml beside config/src; it is not part of Suzuha.
    if [[ -f "$SUZUHA_SRC/Cargo.toml" ]] &&
       ! git -C "$SUZUHA_SRC" ls-files --error-unmatch Cargo.toml >/dev/null 2>&1 &&
       grep -q 'name = "amane-shell"' "$SUZUHA_SRC/Cargo.toml"; then
        rm -f "$SUZUHA_SRC/Cargo.toml"
    fi
    require_clean_repo "$SUZUHA_SRC" "Checkout do Suzuha"
    git -C "$SUZUHA_SRC" fetch origin "$SUZUHA_BRANCH"
    if git -C "$SUZUHA_SRC" show-ref --verify --quiet "refs/heads/$SUZUHA_BRANCH"; then
        git -C "$SUZUHA_SRC" switch "$SUZUHA_BRANCH"
    else
        git -C "$SUZUHA_SRC" switch --track -c "$SUZUHA_BRANCH" "origin/$SUZUHA_BRANCH"
    fi
    git -C "$SUZUHA_SRC" pull --ff-only origin "$SUZUHA_BRANCH"
fi

SUZUHA_COMMIT="$(git -C "$SUZUHA_SRC" rev-parse HEAD)"
SUZUHA_SOURCE_HASH="$(
    git -C "$SUZUHA_SRC" rev-parse HEAD:src HEAD:shaders HEAD:cava.conf |
        sha256sum | cut -d' ' -f1
)"
PATCH_HASH="$(sha256sum "$SCRIPT_DIR/patches/suzuha-wallbash.py" | cut -d' ' -f1)"
BUILD_FINGERPRINT="$SUZUHA_SOURCE_HASH:$PATCH_HASH:$WALLBASH_PATCH_VERSION:$AMANE_LIBRARY_HASH"
BUILD_MARKER="$STATE_DIR/suzuha-build"
NEEDS_BUILD=0
if [[ ! -x "$AMANE_SHELL" || ! -f "$BUILD_MARKER" || "$(<"$BUILD_MARKER")" != "$BUILD_FINGERPRINT" ]]; then
    NEEDS_BUILD=1
fi

if ((NEEDS_BUILD)); then
    say "Preparando fonte compilável do Suzuha"
    TMP_SUZUHA="$(mktemp -d)"
    cp -a "$SUZUHA_SRC/." "$TMP_SUZUHA/"
    rm -rf "$TMP_SUZUHA/.git"
    python3 "$SCRIPT_DIR/patches/suzuha-wallbash.py" "$TMP_SUZUHA"

    if [[ -e "$AMANE_CONFIG" ]]; then
        backup_path "$AMANE_CONFIG"
    fi
    mkdir -p "$(dirname "$AMANE_CONFIG")"
    mv "$TMP_SUZUHA" "$AMANE_CONFIG"
    TMP_SUZUHA=""
    printf '%s\n' "$SUZUHA_SOURCE_HASH:$PATCH_HASH:$WALLBASH_PATCH_VERSION" > "$AMANE_CONFIG/.my-rice-managed"

    say "Compilando Suzuha (somente porque houve atualizacao/patch)"
    amane compile
    printf '%s\n' "$BUILD_FINGERPRINT" > "$BUILD_MARKER"
    ok "Suzuha compilado."
else
    skip "Suzuha e Amane não mudaram; compilação ignorada."
fi

# Keep the palette-following preferences enabled even when no build was needed.
say "Verificando preferências de cores dinâmicas"
python3 - "$HOME/.local/state/amane/settings" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
updates = {
    "scheme": "dynamic",
    "color_mode": "auto",
    "manual_accent": "false",
    "follow_wallpaper": "true",
}
lines = path.read_text().splitlines() if path.exists() else []
seen = set()
result = []

for line in lines:
    key = line.split("=", 1)[0] if "=" in line else None
    if key in updates:
        result.append(f"{key}={updates[key]}")
        seen.add(key)
    else:
        result.append(line)

for key, value in updates.items():
    if key not in seen:
        result.append(f"{key}={value}")

path.parent.mkdir(parents=True, exist_ok=True)
path.write_text("\n".join(result).rstrip() + "\n")
PY

say "Instalando sincronização Wallbash"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-colors.sh" "$HOME/.local/bin/wallbash-colors.sh"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-sync.sh" "$HOME/.local/bin/wallbash-sync.sh"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-watch.sh" "$HOME/.local/bin/wallbash-watch.sh"
install -Dm644 "$SCRIPT_DIR/systemd/user/my-rice-wallbash.service" \
    "$HOME/.config/systemd/user/my-rice-wallbash.service"

mkdir -p "$HOME/Pictures/Wallpapers" "$HOME/.config/niri"

if [[ ! -f "$NIRI_THEME" ]]; then
    cat > "$NIRI_THEME" <<EOF_THEME
// Fallback until Wallbash reads the first selected wallpaper.
layout {
    background-color "transparent"
    focus-ring {
        off
    }
    border {
        on
        width 2
        active-gradient from="#cba6f7ff" to="#6c7086ff" angle=45
        inactive-gradient from="#313244ff" to="#45475aff" angle=45
    }
}
overview {
    backdrop-color "#181825"
}
binds {
    Mod+Space { spawn "$AMANE_BIN" "ipc" "call" "launcher" "toggle"; }
    Mod+Shift+W { spawn "$AMANE_BIN" "ipc" "call" "wallpaper" "toggle"; }
    Mod+Shift+C { spawn "$AMANE_BIN" "ipc" "call" "control" "toggle"; }
    Mod+Ctrl+Alt+U { spawn "$AMANE_BIN" "ipc" "call" "utility" "toggle"; }
    Mod+Ctrl+Alt+L { spawn "$AMANE_BIN" "ipc" "call" "lock"; }
}
layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF_THEME
fi

# Migrate generated theme bindings from PATH lookup to the absolute Cargo binary path.
python3 - "$NIRI_THEME" "$AMANE_BIN" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
amane_bin = sys.argv[2]
if path.exists():
    import re

    text = path.read_text()
    text = text.replace('spawn "amane"', f'spawn "{amane_bin}"')
    # Repair the invalid one-line KDL emitted by the previous installer version.
    text = re.sub(
        r"focus-ring\s*\{\s*off\s*\}",
        "focus-ring {\n        off\n    }",
        text,
    )
    path.write_text(text)
PY

if [[ ! -f "$NIRI_CONFIG" ]]; then
    cat > "$NIRI_CONFIG" <<'EOF_NIRI'
spawn-at-startup "amane" "run"
spawn-at-startup "xwayland-satellite"
spawn-at-startup "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"

binds {
    Mod+Return { spawn "kitty"; }
    Mod+Q { close-window; }
    Mod+Shift+E { quit; }
    Mod+Space { spawn "amane" "ipc" "call" "launcher" "toggle"; }
    Mod+Shift+W { spawn "amane" "ipc" "call" "wallpaper" "toggle"; }
    Mod+Shift+C { spawn "amane" "ipc" "call" "control" "toggle"; }
    Mod+Ctrl+Alt+U { spawn "amane" "ipc" "call" "utility" "toggle"; }
    Mod+Ctrl+Alt+L { spawn "amane" "ipc" "call" "lock"; }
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
    Print { spawn "sh" "-c" "grim -g \\"$(slurp)\\" - | wl-copy"; }
}
EOF_NIRI
fi

# Keep existing personal Niri settings. Only append missing startup entries and theme include.
python3 - "$NIRI_CONFIG" "$AMANE_BIN" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
amane_bin = sys.argv[2]
text = path.read_text()
text = text.replace("@AMANE_BIN@", amane_bin)
text = text.replace('spawn-at-startup "amane" "run"', f'spawn-at-startup "{amane_bin}" "run"')
text = text.replace('spawn "amane"', f'spawn "{amane_bin}"')
required = [
    f'spawn-at-startup "{amane_bin}" "run"',
    'spawn-at-startup "xwayland-satellite"',
    'spawn-at-startup "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"',
    'include "wallbash.kdl"',
]
active_lines = {
    line.strip()
    for line in text.splitlines()
    if line.strip() and not line.lstrip().startswith("//")
}
for line in required:
    if line not in active_lines:
        text = text.rstrip() + "\n\n" + line + "\n"
        active_lines.add(line)
path.write_text(text)
PY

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
else
    skip "Configuração de portais existente preservada."
fi

say "Configurando Ly no TTY2"
if systemctl list-unit-files 'ly@.service' --no-legend 2>/dev/null | grep -q 'ly@.service'; then
    sudo systemctl disable getty@tty2.service 2>/dev/null || true
    sudo systemctl enable ly@tty2.service
elif systemctl list-unit-files 'ly.service' --no-legend 2>/dev/null | grep -q '^ly.service'; then
    sudo systemctl disable getty@tty1.service 2>/dev/null || true
    sudo systemctl enable ly.service
else
    warn "Unidade Ly não encontrada; verifique systemctl list-unit-files 'ly*'."
fi

say "Ativando sincronização automática do wallpaper"
systemctl --user daemon-reload
systemctl --user enable --now my-rice-wallbash.service

# Generate colors immediately if an existing Suzuha wallpaper is selected.
"$HOME/.local/bin/wallbash-sync.sh" || true

say "Validando Niri"
niri validate
ok "Niri config válida."

say "Verificação final"
printf 'GPU: %s\n' "$GPU_INFO"
printf 'Amane library hash: %s\n' "$AMANE_LIBRARY_HASH"
printf 'Suzuha commit: %s\n' "$SUZUHA_COMMIT"
printf 'Niri theme: %s\n' "$NIRI_THEME"
printf 'Suzuha config: %s\n' "$AMANE_CONFIG"
printf 'Backup: %s\n' "$BACKUP_ROOT"

cat <<'DONE'

Instalação concluída.
Reinicie a sessão Niri (ou execute sudo reboot).
O watcher Wallbash acompanhará ~/.local/state/amane/wallpaper-selection.
O Amane/Suzuha só será recompilado quando o código-fonte ou o patch mudar.
TTY1 continua disponível para recuperação.
DONE
