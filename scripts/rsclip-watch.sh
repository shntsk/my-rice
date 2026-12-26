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

CLIPBOARD_TMP="$(mktemp)"
cleanup() {
    kill "${DAEMON_PID:-}" 2>/dev/null || true
    wait 2>/dev/null || true
    rm -f "$CLIPBOARD_TMP"
}
trap cleanup EXIT INT TERM

seed_clipboard() {
    local label="$1"
    local mime="$2"
    local wl_type="$3"

    : > "$CLIPBOARD_TMP"
    if wl-paste --type "$wl_type" --no-newline > "$CLIPBOARD_TMP" 2>/dev/null &&
       [[ -s "$CLIPBOARD_TMP" ]]; then
        if "$RSCLIPD" store --mime "$mime" < "$CLIPBOARD_TMP" >/dev/null; then
            printf '[rsclip] Importado clipboard atual: %s.\n' "$label"
        fi
    fi
}

# rsclipd watch only observes clipboard changes after it starts. Import the
# current regular clipboard first so the history is not empty after login.
seed_clipboard "texto" "text/plain" "text"
seed_clipboard "imagem PNG" "image/png" "image/png"
seed_clipboard "arquivos" "text/uri-list" "text/uri-list"


"$RSCLIPD" watch &
DAEMON_PID=$!

set +e
wait "$DAEMON_PID"
STATUS=$?
set -e
if ((STATUS == 0)); then
    exit 1
fi
exit "$STATUS"
