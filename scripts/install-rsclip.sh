#!/usr/bin/env bash
set -Eeuo pipefail

readonly RSCLIP_VERSION="0.1.26"
readonly REPOSITORY="https://github.com/jR4dh3y/rsclip.git"
readonly INSTALL_DIR="$HOME/.local/bin"
readonly STATE_DIR="$HOME/.local/state/my-rice"
readonly VERSION_MARKER="$STATE_DIR/rsclip-version"

[[ "$(id -u)" -ne 0 ]] || {
    printf '[rsclip] Execute este script como usuário normal, não como root.\n' >&2
    exit 1
}
command -v git >/dev/null 2>&1 || {
    printf '[rsclip] git não foi encontrado.\n' >&2
    exit 1
}
command -v cargo >/dev/null 2>&1 || {
    printf '[rsclip] cargo não foi encontrado.\n' >&2
    exit 1
}
command -v rustc >/dev/null 2>&1 || {
    printf '[rsclip] rustc não foi encontrado.\n' >&2
    exit 1
}

mkdir -p "$INSTALL_DIR" "$STATE_DIR"

if [[ -x "$INSTALL_DIR/rsclip" && -x "$INSTALL_DIR/rsclipd" &&
      -r "$VERSION_MARKER" && "$(<"$VERSION_MARKER")" == "$RSCLIP_VERSION" ]]; then
    printf '[rsclip] v%s já está instalado em %s.\n' "$RSCLIP_VERSION" "$INSTALL_DIR"
else
    TMP_DIR="$(mktemp -d)"
    cleanup() {
        rm -rf "$TMP_DIR"
    }
    trap cleanup EXIT

    printf '[rsclip] Baixando a tag oficial v%s...\n' "$RSCLIP_VERSION"
    git clone --depth 1 --branch "v$RSCLIP_VERSION" --single-branch "$REPOSITORY" "$TMP_DIR/source"

    grep -Fqx 'version = "0.1.26"' "$TMP_DIR/source/crates/rsclip-ui/Cargo.toml" || {
        printf '[rsclip] A versão do crate UI não corresponde a v%s.\n' "$RSCLIP_VERSION" >&2
        exit 1
    }
    grep -Fqx 'version = "0.1.26"' "$TMP_DIR/source/crates/rsclip-daemon/Cargo.toml" || {
        printf '[rsclip] A versão do daemon não corresponde a v%s.\n' "$RSCLIP_VERSION" >&2
        exit 1
    }

    printf '[rsclip] Compilando rsclip e rsclipd com Cargo...\n'
    cargo build --manifest-path "$TMP_DIR/source/Cargo.toml" \
        --release --locked -p rsclip-ui -p rsclip-daemon --bins

    [[ -x "$TMP_DIR/source/target/release/rsclip" ]] || {
        printf '[rsclip] O binário rsclip não foi gerado.\n' >&2
        exit 1
    }
    [[ -x "$TMP_DIR/source/target/release/rsclipd" ]] || {
        printf '[rsclip] O binário rsclipd não foi gerado.\n' >&2
        exit 1
    }

    for binary in rsclip rsclipd; do
        if [[ -e "$INSTALL_DIR/$binary" && ! -r "$VERSION_MARKER" ]]; then
            backup_dir="$HOME/.local/share/my-rice-backup/rsclip-pre-$RSCLIP_VERSION"
            mkdir -p "$backup_dir"
            mv "$INSTALL_DIR/$binary" "$backup_dir/$binary"
            printf '[rsclip] Binário anterior guardado em %s.\n' "$backup_dir/$binary"
        fi
        install -Dm755 "$TMP_DIR/source/target/release/$binary" "$INSTALL_DIR/$binary"
    done

    printf '%s\n' "$RSCLIP_VERSION" > "$VERSION_MARKER"
    printf '[rsclip] v%s instalado em %s.\n' "$RSCLIP_VERSION" "$INSTALL_DIR"
fi

# Remove the outdated AUR binary package so its older /usr/bin executables
# cannot shadow the source-built binaries used by my-rice.
if command -v pacman >/dev/null 2>&1 && pacman -Qq rsclip-bin >/dev/null 2>&1; then
    printf '[rsclip] Removendo o pacote AUR antigo rsclip-bin...\n'
    sudo pacman -R --noconfirm rsclip-bin
fi

[[ -x "$INSTALL_DIR/rsclip" && -x "$INSTALL_DIR/rsclipd" ]] || {
    printf '[rsclip] Os binários instalados não passaram na verificação final.\n' >&2
    exit 1
}

"$INSTALL_DIR/rsclipd" help | grep -Fq 'toggle' || {
    printf '[rsclip] O rsclipd instalado não oferece o comando toggle.\n' >&2
    exit 1
}
"$INSTALL_DIR/rsclip" help | grep -Fq 'preload' || {
    printf '[rsclip] O rsclip instalado não oferece o comando preload.\n' >&2
    exit 1
}
