#!/usr/bin/env bash
set -Eeuo pipefail

RSCLIPD="$HOME/.local/bin/rsclipd"
command -v wl-paste >/dev/null 2>&1 || {
    printf '[rsclip] wl-paste não encontrado.\n' >&2
    exit 1
}
[[ -x "$RSCLIPD" ]] || {
    printf '[rsclip] rsclipd não encontrado em %s.\n' "$RSCLIPD" >&2
    exit 1
}

SELECTION_TMP="$(mktemp)"
cleanup() {
    kill "${PRIMARY_PID:-}" 2>/dev/null || true
    kill "${DAEMON_PID:-}" 2>/dev/null || true
    wait 2>/dev/null || true
    rm -f "$SELECTION_TMP"
}
trap cleanup EXIT INT TERM

seed_selection() {
    local label="$1"
    local mime="$2"
    local wl_type="$3"
    shift 3

    : > "$SELECTION_TMP"
    if wl-paste "$@" --type "$wl_type" --no-newline > "$SELECTION_TMP" 2>/dev/null &&
       [[ -s "$SELECTION_TMP" ]]; then
        if "$RSCLIPD" store --mime "$mime" < "$SELECTION_TMP" >/dev/null; then
            printf '[rsclip] Importada seleção atual: %s.\n' "$label"
        fi
    fi
}

# rsclipd watch only observes clipboard changes after it starts. Import the
# current regular clipboard first so the history is not empty after login.
seed_selection "texto" "text/plain" "text"
seed_selection "imagem PNG" "image/png" "image/png"
seed_selection "arquivos" "text/uri-list" "text/uri-list"

# Preserve the old my-rice behavior: track the Wayland primary text selection too.
seed_selection "seleção primária" "text/plain" "text" --primary

watch_primary() {
    while true; do
        wl-paste --primary --type text --watch "$RSCLIPD" store --mime text/plain 2>/dev/null || true
        sleep 2
    done
}

"$RSCLIPD" watch &
DAEMON_PID=$!
watch_primary &
PRIMARY_PID=$!

set +e
wait "$DAEMON_PID"
STATUS=$?
set -e
if ((STATUS == 0)); then
    exit 1
fi
exit "$STATUS"
