#!/usr/bin/env bash
# Keep both regular and primary selections in cliphist.
set -Eeuo pipefail

command -v wl-paste >/dev/null 2>&1
command -v cliphist >/dev/null 2>&1

pids=()
cleanup() {
    for pid in "${pids[@]}"; do
        kill "$pid" 2>/dev/null || true
    done
    wait 2>/dev/null || true
}
trap cleanup EXIT INT TERM

wl-paste --type text --watch cliphist store &
pids+=("$!")
wl-paste --primary --type text --watch cliphist store &
pids+=("$!")

# If either watcher exits, systemd restarts both.
wait -n "${pids[@]}"
exit 1
