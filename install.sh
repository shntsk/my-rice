#!/usr/bin/env bash
# CachyOS Minimal -> Niri + Ly + Amane(dev) + Suzuha + Wallbash + Intel graphics + paru + Brave
# Run from a TTY as your regular user: bash install.sh

set -Eeuo pipefail
IFS=$'\n\t'

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly AMANE_REPO="https://github.com/MystiaFin/amane.git"
readonly SUZUHA_REPO="https://github.com/MystiaFin/suzuha.git"
readonly WALLPAPER_REPO="https://github.com/MystiaFin/Wallpapers.git"
readonly WALLPAPER_BRANCH="main"
readonly AMANE_BRANCH="dev"
readonly SUZUHA_BRANCH="main"
readonly WALLBASH_PATCH_VERSION="3"

readonly STAMP="$(date +%Y%m%d-%H%M%S)"
readonly BACKUP_ROOT="$HOME/.local/share/my-rice-backup/$STAMP"
readonly STATE_DIR="$HOME/.local/state/my-rice"
readonly SRC_ROOT="$HOME/src"
readonly AMANE_SRC="$SRC_ROOT/amane"
readonly SUZUHA_SRC="$SRC_ROOT/suzuha"
readonly AMANE_CONFIG="$HOME/.config/amane"
readonly NIRI_CONFIG="$HOME/.config/niri/config.kdl"
readonly NIRI_THEME="$HOME/.config/niri/wallbash.kdl"
readonly NIRI_KEYBINDS="$HOME/.config/niri/keybinds.kdl"
readonly WALLPAPER_DIR="$HOME/Pictures/Wallpapers/MystiaFin"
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
0xrinful-style keybinds + GTK light/dark + Wallpapers + Brave
========================================================

- Keybinds seguem o layout de 0xrinful/dotfiles, usando IPCs do Amane/Suzuha.
- Auto/Light/Dark no Suzuha controla Niri, GTK/libadwaita e Kitty.
- Wallbash atualiza Niri quando o wallpaper ou color_mode muda.
- Wallpapers vêm de MystiaFin/Wallpapers.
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
    base-devel git git-lfs curl wget ca-certificates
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
    noto-fonts noto-fonts-emoji gsettings-desktop-schemas
    brightnessctl playerctl wl-clipboard grim slurp fuzzel cliphist hyprpicker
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

 
say "Configurando Git LFS para os wallpapers"
command -v git-lfs >/dev/null 2>&1 || die "git-lfs não foi instalado."
git lfs install --skip-repo

say "Instalando wallpapers MystiaFin"
mkdir -p "$(dirname "$WALLPAPER_DIR")"
if [[ -d "$WALLPAPER_DIR/.git" ]]; then
    WALL_REMOTE="$(git -C "$WALLPAPER_DIR" remote get-url origin 2>/dev/null || true)"
    if [[ "$WALL_REMOTE" == *"MystiaFin/Wallpapers"* ]]; then
        if [[ -z "$(git -C "$WALLPAPER_DIR" status --porcelain)" ]]; then
            git -C "$WALLPAPER_DIR" fetch origin "$WALLPAPER_BRANCH"
            git -C "$WALLPAPER_DIR" pull --ff-only origin "$WALLPAPER_BRANCH"
            git -C "$WALLPAPER_DIR" lfs pull origin "$WALLPAPER_BRANCH"
        else
            warn "Wallpapers tem alterações locais; preservando sua cópia sem atualizar."
        fi
    else
        die "$WALLPAPER_DIR já contém outro repositório Git. Não vou sobrescrevê-lo."
    fi
else
    if [[ -e "$WALLPAPER_DIR" ]]; then
        backup_path "$WALLPAPER_DIR"
    fi
    git clone --depth 1 --branch "$WALLPAPER_BRANCH" "$WALLPAPER_REPO" "$WALLPAPER_DIR"
    git -C "$WALLPAPER_DIR" lfs pull origin "$WALLPAPER_BRANCH"
fi

# The wallpaper repository stores its images in Git LFS. Refuse to continue
# with pointer files, otherwise Suzuha can list them but cannot decode them.
WALLPAPER_COUNT=0
while IFS= read -r -d '' wallpaper; do
    WALLPAPER_COUNT=$((WALLPAPER_COUNT + 1))
    if grep -a -q "^version https://git-lfs.github.com/spec/v1$" "$wallpaper"; then
        die "Imagem ainda é um ponteiro Git LFS: $wallpaper. Verifique a conexão e execute git lfs pull."
    fi
done < <(find "$WALLPAPER_DIR" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \) -print0)

[[ "$WALLPAPER_COUNT" -gt 0 ]] || die "Nenhuma imagem PNG/JPG/JPEG encontrada em $WALLPAPER_DIR."
ok "$WALLPAPER_COUNT wallpapers reais disponíveis em $WALLPAPER_DIR."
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
AMANE_CLI_HASH="$(
    git -C "$AMANE_SRC" rev-parse HEAD:cli HEAD:Cargo.toml HEAD:Cargo.lock |
        sha256sum | cut -d' ' -f1
)"
AMANE_BUILD_HASH="$AMANE_LIBRARY_HASH:$AMANE_CLI_HASH"
AMANE_MARKER="$STATE_DIR/amane-cli.build-hash"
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

if [[ -x "$AMANE_BIN" && -f "$AMANE_MARKER" && "$(<"$AMANE_MARKER")" == "$AMANE_BUILD_HASH" ]]; then
    skip "Amane CLI e biblioteca já correspondem ao código atual."
elif [[ -x "$AMANE_BIN" && ! -f "$AMANE_MARKER" && "$CACHE_MATCH" -eq 1 ]]; then
    CLI_SOURCE_TIME="$(git -C "$AMANE_SRC" log -1 --format=%ct HEAD -- cli Cargo.toml Cargo.lock)"
    BIN_TIME="$(stat -c %Y "$AMANE_BIN")"
    if ((BIN_TIME >= CLI_SOURCE_TIME)); then
        printf '%s\n' "$AMANE_BUILD_HASH" > "$AMANE_MARKER"
        skip "CLI Amane existente já é posterior ao código dev atual; fingerprint inicial gravado."
    else
        say "CLI Amane é anterior ao código atual; recompilando uma vez."
        (
            cd "$AMANE_SRC"
            cargo install --path cli --locked --force
        )
        printf '%s\n' "$AMANE_BUILD_HASH" > "$AMANE_MARKER"
    fi
else
    say "Compilando Amane porque o CLI/biblioteca mudou ou não pôde ser verificado"
    (
        cd "$AMANE_SRC"
        cargo install --path cli --locked --force
    )
    [[ -x "$AMANE_BIN" ]] || die "Binário Amane não encontrado após a compilação."
    printf '%s\n' "$AMANE_BUILD_HASH" > "$AMANE_MARKER"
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
    git -C "$SUZUHA_SRC" rev-parse HEAD:src HEAD:shaders HEAD:cava.conf HEAD:Cargo.lock |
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
say "Configurando preferências de tema sem sobrescrever Light/Dark escolhidos"
python3 - "$HOME/.local/state/amane/settings" "$STATE_DIR/integrations-initialized" <<'PY'
from pathlib import Path
import sys

settings_path = Path(sys.argv[1])
integration_marker = Path(sys.argv[2])
wallpaper_folder = "~/Pictures/Wallpapers/MystiaFin"

lines = settings_path.read_text().splitlines() if settings_path.exists() else []
values = {}
order = []
for line in lines:
    if "=" not in line:
        continue
    key, value = line.split("=", 1)
    key = key.strip()
    if key not in values:
        order.append(key)
    values[key] = value.strip()

# Point the picker to the downloaded collection when it still uses Amane's default folder.
if values.get("wallpaper_folder") in (None, "", "~/Pictures/Wallpapers"):
    values["wallpaper_folder"] = wallpaper_folder

# Wallpaper colors stay enabled unless the user explicitly disabled them.
values.setdefault("follow_wallpaper", "true")

# On the first managed install, opt in to GTK and Kitty so applications follow Suzuha's
# current Auto/Light/Dark mode. Later runs preserve the user's choice in Suzuha Settings.
if not integration_marker.exists():
    values["integration_gtk"] = "true"
    values["integration_terminal"] = "true"

for key in ("wallpaper_folder", "follow_wallpaper", "integration_gtk", "integration_terminal"):
    if key not in order:
        order.append(key)

settings_path.parent.mkdir(parents=True, exist_ok=True)
settings_path.write_text("".join(f"{key}={values[key]}\n" for key in order))
integration_marker.parent.mkdir(parents=True, exist_ok=True)
integration_marker.touch(exist_ok=True)
PY

# Amane's GTK integration owns this stylesheet symlink. Preserve an existing custom file once.
if [[ ! -f "$STATE_DIR/gtk-css-backed-up" && ( -e "$HOME/.config/gtk-4.0/gtk.css" || -L "$HOME/.config/gtk-4.0/gtk.css" ) ]]; then
    backup_path "$HOME/.config/gtk-4.0/gtk.css"
    touch "$STATE_DIR/gtk-css-backed-up"
fi

# Kitty reads Amane's generated palette and can be recolored while running.
KITTY_CONFIG="$HOME/.config/kitty/kitty.conf"
KITTY_COLORS="$HOME/.local/state/amane/terminal-colors-kitty.conf"
mkdir -p "$(dirname "$KITTY_CONFIG")" "$(dirname "$KITTY_COLORS")"
touch "$KITTY_COLORS"
if [[ -e "$KITTY_CONFIG" && ! -f "$STATE_DIR/kitty-config-backed-up" ]]; then
    mkdir -p "$BACKUP_ROOT"
    cp -a "$KITTY_CONFIG" "$BACKUP_ROOT/kitty.conf"
    touch "$STATE_DIR/kitty-config-backed-up"
fi
python3 - "$KITTY_CONFIG" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
required = [
    "allow_remote_control socket-only",
    "listen_on unix:@amane-kitty",
    "include ~/.local/state/amane/terminal-colors-kitty.conf",
]
lines = path.read_text().splitlines() if path.exists() else []
for line in required:
    if line not in lines:
        lines.append(line)
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text("\n".join(lines).rstrip() + "\n")
PY

say "Instalando sincronização Wallbash"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-colors.sh" "$HOME/.local/bin/wallbash-colors.sh"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-sync.sh" "$HOME/.local/bin/wallbash-sync.sh"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-watch.sh" "$HOME/.local/bin/wallbash-watch.sh"
install -Dm644 "$SCRIPT_DIR/systemd/user/my-rice-wallbash.service" \
    "$HOME/.config/systemd/user/my-rice-wallbash.service"

mkdir -p "$HOME/Pictures/Wallpapers" "$HOME/.config/niri"

if [[ ! -f "$NIRI_THEME" ]]; then
    cat > "$NIRI_THEME" <<'EOF_THEME'
// Fallback until the first wallpaper palette is generated.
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
layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF_THEME
fi

# Repair the old invalid one-line KDL and migrate any previous "amane" commands.
python3 - "$NIRI_THEME" "$AMANE_BIN" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
amane_bin = sys.argv[2]
text = path.read_text()
text = text.replace('spawn "amane"', f'spawn "{amane_bin}"')
text = re.sub(
    r"focus-ring\s*\{\s*off\s*\}",
    "focus-ring {\n        off\n    }",
    text,
)
path.write_text(text)
PY

# Render managed keybinds to a temporary file, then preserve any local edits in backup.
KEYBINDS_TMP="$(mktemp)"
cp "$SCRIPT_DIR/config/niri/keybinds.kdl" "$KEYBINDS_TMP"
python3 - "$KEYBINDS_TMP" "$AMANE_BIN" "$HOME" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
text = text.replace("@AMANE_BIN@", sys.argv[2])
text = text.replace("@HOME@", sys.argv[3])
path.write_text(text)
PY
KEYBINDS_HASH="$(sha256sum "$KEYBINDS_TMP" | cut -d' ' -f1)"
KEYBINDS_MARKER="$STATE_DIR/keybinds.sha256"
if [[ -e "$NIRI_KEYBINDS" ]]; then
    CURRENT_KEYBINDS_HASH="$(sha256sum "$NIRI_KEYBINDS" | cut -d' ' -f1)"
    PREVIOUS_KEYBINDS_HASH="$(cat "$KEYBINDS_MARKER" 2>/dev/null || true)"
    if [[ -z "$PREVIOUS_KEYBINDS_HASH" || "$CURRENT_KEYBINDS_HASH" != "$PREVIOUS_KEYBINDS_HASH" ]]; then
        backup_path "$NIRI_KEYBINDS"
    fi
fi
install -Dm644 "$KEYBINDS_TMP" "$NIRI_KEYBINDS"
printf '%s\n' "$KEYBINDS_HASH" > "$KEYBINDS_MARKER"
rm -f "$KEYBINDS_TMP"

# Install helpers referenced by the keybinds.
install -Dm755 "$SCRIPT_DIR/scripts/cliphist.sh" "$HOME/.local/bin/cliphist.sh"
install -Dm755 "$SCRIPT_DIR/scripts/volumecontrol.sh" "$HOME/.local/bin/volumecontrol.sh"
install -Dm755 "$SCRIPT_DIR/scripts/brightnesscontrol.sh" "$HOME/.local/bin/brightnesscontrol.sh"
install -Dm755 "$SCRIPT_DIR/scripts/keyboardswitch.sh" "$HOME/.local/bin/keyboardswitch.sh"
install -Dm755 "$SCRIPT_DIR/scripts/session-init.sh" "$HOME/.local/bin/my-rice-session-init.sh"

if [[ -f "$NIRI_CONFIG" ]]; then
    if [[ ! -f "$STATE_DIR/niri-config-original-backed-up" ]]; then
        mkdir -p "$BACKUP_ROOT"
        cp -a "$NIRI_CONFIG" "$BACKUP_ROOT/config.kdl"
        touch "$STATE_DIR/niri-config-original-backed-up"
        ok "Cópia da configuração Niri original salva em $BACKUP_ROOT/config.kdl."
    fi
else
    cat > "$NIRI_CONFIG" <<'EOF_NIRI'
// my-rice: CachyOS + Niri + Amane/Suzuha
EOF_NIRI
    touch "$STATE_DIR/niri-config-original-backed-up"
fi

# Drop old binds from the generated theme, then load the 0xrinful layout
# through a dedicated include. App/panel actions are routed to real Suzuha IPCs.
python3 "$SCRIPT_DIR/scripts/apply-niri-config.py" --strip-binds "$NIRI_THEME"
python3 "$SCRIPT_DIR/scripts/apply-niri-config.py" "$NIRI_CONFIG" "$AMANE_BIN"

grep -Fqx 'include "keybinds.kdl"' "$NIRI_CONFIG" || die "O include keybinds.kdl não foi aplicado ao Niri."
[[ -s "$NIRI_KEYBINDS" ]] || die "Arquivo de keybinds do Niri ausente."
for ipc in launcher wallpaper control utility lock settings mixer power; do
    grep -Fq "\"ipc\" \"call\" \"$ipc\"" "$NIRI_KEYBINDS" || \
        die "Keybinds não contêm o IPC Amane/Suzuha esperado: $ipc."
done
ok "Keybinds 0xrinful instalados e conectados aos IPCs do Amane/Suzuha."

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
printf 'Amane build hash: %s\n' "$AMANE_BUILD_HASH"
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
 "$wallpaper"; then
        die "Imagem ainda é um ponteiro Git LFS: $wallpaper. Verifique a conexão e execute git lfs pull."
    fi
done < <(find "$WALLPAPER_DIR" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \\) -print0)

[[ "$WALLPAPER_COUNT" -gt 0 ]] || die "Nenhuma imagem PNG/JPG/JPEG encontrada em $WALLPAPER_DIR."
ok "$WALLPAPER_COUNT wallpapers reais disponíveis em $WALLPAPER_DIR."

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
AMANE_CLI_HASH="$(
    git -C "$AMANE_SRC" rev-parse HEAD:cli HEAD:Cargo.toml HEAD:Cargo.lock |
        sha256sum | cut -d' ' -f1
)"
AMANE_BUILD_HASH="$AMANE_LIBRARY_HASH:$AMANE_CLI_HASH"
AMANE_MARKER="$STATE_DIR/amane-cli.build-hash"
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

if [[ -x "$AMANE_BIN" && -f "$AMANE_MARKER" && "$(<"$AMANE_MARKER")" == "$AMANE_BUILD_HASH" ]]; then
    skip "Amane CLI e biblioteca já correspondem ao código atual."
elif [[ -x "$AMANE_BIN" && ! -f "$AMANE_MARKER" && "$CACHE_MATCH" -eq 1 ]]; then
    CLI_SOURCE_TIME="$(git -C "$AMANE_SRC" log -1 --format=%ct HEAD -- cli Cargo.toml Cargo.lock)"
    BIN_TIME="$(stat -c %Y "$AMANE_BIN")"
    if ((BIN_TIME >= CLI_SOURCE_TIME)); then
        printf '%s\n' "$AMANE_BUILD_HASH" > "$AMANE_MARKER"
        skip "CLI Amane existente já é posterior ao código dev atual; fingerprint inicial gravado."
    else
        say "CLI Amane é anterior ao código atual; recompilando uma vez."
        (
            cd "$AMANE_SRC"
            cargo install --path cli --locked --force
        )
        printf '%s\n' "$AMANE_BUILD_HASH" > "$AMANE_MARKER"
    fi
else
    say "Compilando Amane porque o CLI/biblioteca mudou ou não pôde ser verificado"
    (
        cd "$AMANE_SRC"
        cargo install --path cli --locked --force
    )
    [[ -x "$AMANE_BIN" ]] || die "Binário Amane não encontrado após a compilação."
    printf '%s\n' "$AMANE_BUILD_HASH" > "$AMANE_MARKER"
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
    git -C "$SUZUHA_SRC" rev-parse HEAD:src HEAD:shaders HEAD:cava.conf HEAD:Cargo.lock |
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
say "Configurando preferências de tema sem sobrescrever Light/Dark escolhidos"
python3 - "$HOME/.local/state/amane/settings" "$STATE_DIR/integrations-initialized" <<'PY'
from pathlib import Path
import sys

settings_path = Path(sys.argv[1])
integration_marker = Path(sys.argv[2])
wallpaper_folder = "~/Pictures/Wallpapers/MystiaFin"

lines = settings_path.read_text().splitlines() if settings_path.exists() else []
values = {}
order = []
for line in lines:
    if "=" not in line:
        continue
    key, value = line.split("=", 1)
    key = key.strip()
    if key not in values:
        order.append(key)
    values[key] = value.strip()

# Point the picker to the downloaded collection when it still uses Amane's default folder.
if values.get("wallpaper_folder") in (None, "", "~/Pictures/Wallpapers"):
    values["wallpaper_folder"] = wallpaper_folder

# Wallpaper colors stay enabled unless the user explicitly disabled them.
values.setdefault("follow_wallpaper", "true")

# On the first managed install, opt in to GTK and Kitty so applications follow Suzuha's
# current Auto/Light/Dark mode. Later runs preserve the user's choice in Suzuha Settings.
if not integration_marker.exists():
    values["integration_gtk"] = "true"
    values["integration_terminal"] = "true"

for key in ("wallpaper_folder", "follow_wallpaper", "integration_gtk", "integration_terminal"):
    if key not in order:
        order.append(key)

settings_path.parent.mkdir(parents=True, exist_ok=True)
settings_path.write_text("".join(f"{key}={values[key]}\n" for key in order))
integration_marker.parent.mkdir(parents=True, exist_ok=True)
integration_marker.touch(exist_ok=True)
PY

# Amane's GTK integration owns this stylesheet symlink. Preserve an existing custom file once.
if [[ ! -f "$STATE_DIR/gtk-css-backed-up" && ( -e "$HOME/.config/gtk-4.0/gtk.css" || -L "$HOME/.config/gtk-4.0/gtk.css" ) ]]; then
    backup_path "$HOME/.config/gtk-4.0/gtk.css"
    touch "$STATE_DIR/gtk-css-backed-up"
fi

# Kitty reads Amane's generated palette and can be recolored while running.
KITTY_CONFIG="$HOME/.config/kitty/kitty.conf"
KITTY_COLORS="$HOME/.local/state/amane/terminal-colors-kitty.conf"
mkdir -p "$(dirname "$KITTY_CONFIG")" "$(dirname "$KITTY_COLORS")"
touch "$KITTY_COLORS"
if [[ -e "$KITTY_CONFIG" && ! -f "$STATE_DIR/kitty-config-backed-up" ]]; then
    mkdir -p "$BACKUP_ROOT"
    cp -a "$KITTY_CONFIG" "$BACKUP_ROOT/kitty.conf"
    touch "$STATE_DIR/kitty-config-backed-up"
fi
python3 - "$KITTY_CONFIG" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
required = [
    "allow_remote_control socket-only",
    "listen_on unix:@amane-kitty",
    "include ~/.local/state/amane/terminal-colors-kitty.conf",
]
lines = path.read_text().splitlines() if path.exists() else []
for line in required:
    if line not in lines:
        lines.append(line)
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text("\n".join(lines).rstrip() + "\n")
PY

say "Instalando sincronização Wallbash"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-colors.sh" "$HOME/.local/bin/wallbash-colors.sh"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-sync.sh" "$HOME/.local/bin/wallbash-sync.sh"
install -Dm755 "$SCRIPT_DIR/scripts/wallbash-watch.sh" "$HOME/.local/bin/wallbash-watch.sh"
install -Dm644 "$SCRIPT_DIR/systemd/user/my-rice-wallbash.service" \
    "$HOME/.config/systemd/user/my-rice-wallbash.service"

mkdir -p "$HOME/Pictures/Wallpapers" "$HOME/.config/niri"

if [[ ! -f "$NIRI_THEME" ]]; then
    cat > "$NIRI_THEME" <<'EOF_THEME'
// Fallback until the first wallpaper palette is generated.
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
layer-rule {
    match namespace="^wallpaper$"
    place-within-backdrop true
}
EOF_THEME
fi

# Repair the old invalid one-line KDL and migrate any previous "amane" commands.
python3 - "$NIRI_THEME" "$AMANE_BIN" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
amane_bin = sys.argv[2]
text = path.read_text()
text = text.replace('spawn "amane"', f'spawn "{amane_bin}"')
text = re.sub(
    r"focus-ring\s*\{\s*off\s*\}",
    "focus-ring {\n        off\n    }",
    text,
)
path.write_text(text)
PY

# Render managed keybinds to a temporary file, then preserve any local edits in backup.
KEYBINDS_TMP="$(mktemp)"
cp "$SCRIPT_DIR/config/niri/keybinds.kdl" "$KEYBINDS_TMP"
python3 - "$KEYBINDS_TMP" "$AMANE_BIN" "$HOME" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
text = text.replace("@AMANE_BIN@", sys.argv[2])
text = text.replace("@HOME@", sys.argv[3])
path.write_text(text)
PY
KEYBINDS_HASH="$(sha256sum "$KEYBINDS_TMP" | cut -d' ' -f1)"
KEYBINDS_MARKER="$STATE_DIR/keybinds.sha256"
if [[ -e "$NIRI_KEYBINDS" ]]; then
    CURRENT_KEYBINDS_HASH="$(sha256sum "$NIRI_KEYBINDS" | cut -d' ' -f1)"
    PREVIOUS_KEYBINDS_HASH="$(cat "$KEYBINDS_MARKER" 2>/dev/null || true)"
    if [[ -z "$PREVIOUS_KEYBINDS_HASH" || "$CURRENT_KEYBINDS_HASH" != "$PREVIOUS_KEYBINDS_HASH" ]]; then
        backup_path "$NIRI_KEYBINDS"
    fi
fi
install -Dm644 "$KEYBINDS_TMP" "$NIRI_KEYBINDS"
printf '%s\n' "$KEYBINDS_HASH" > "$KEYBINDS_MARKER"
rm -f "$KEYBINDS_TMP"

# Install helpers referenced by the keybinds.
install -Dm755 "$SCRIPT_DIR/scripts/cliphist.sh" "$HOME/.local/bin/cliphist.sh"
install -Dm755 "$SCRIPT_DIR/scripts/volumecontrol.sh" "$HOME/.local/bin/volumecontrol.sh"
install -Dm755 "$SCRIPT_DIR/scripts/brightnesscontrol.sh" "$HOME/.local/bin/brightnesscontrol.sh"
install -Dm755 "$SCRIPT_DIR/scripts/keyboardswitch.sh" "$HOME/.local/bin/keyboardswitch.sh"
install -Dm755 "$SCRIPT_DIR/scripts/session-init.sh" "$HOME/.local/bin/my-rice-session-init.sh"

if [[ -f "$NIRI_CONFIG" ]]; then
    if [[ ! -f "$STATE_DIR/niri-config-original-backed-up" ]]; then
        mkdir -p "$BACKUP_ROOT"
        cp -a "$NIRI_CONFIG" "$BACKUP_ROOT/config.kdl"
        touch "$STATE_DIR/niri-config-original-backed-up"
        ok "Cópia da configuração Niri original salva em $BACKUP_ROOT/config.kdl."
    fi
else
    cat > "$NIRI_CONFIG" <<'EOF_NIRI'
// my-rice: CachyOS + Niri + Amane/Suzuha
EOF_NIRI
    touch "$STATE_DIR/niri-config-original-backed-up"
fi

# Drop the old IPC binds that previous versions placed inside wallbash.kdl.
python3 "$SCRIPT_DIR/scripts/apply-niri-config.py" --strip-binds "$NIRI_THEME"
python3 "$SCRIPT_DIR/scripts/apply-niri-config.py" "$NIRI_CONFIG" "$AMANE_BIN"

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
printf 'Amane build hash: %s\n' "$AMANE_BUILD_HASH"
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
