#!/bin/sh
# Instant toggle for the resident HyprValley two-pane app launcher (Super+Space).
set -eu

pid_file="${XDG_RUNTIME_DIR:-/tmp}/hypr-app-launcher.pid"
if [ -r "$pid_file" ]; then
    pid=$(cat "$pid_file" 2>/dev/null || true)
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        cmd=$(ps -p "$pid" -o args= 2>/dev/null || true)
        case "$cmd" in
            *app-launcher.py*)
                kill -USR1 "$pid" 2>/dev/null && exit 0
                ;;
        esac
    fi
fi

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-panel"
mkdir -p "$state_dir"
nohup python3 "$HOME/.config/hypr/app-launcher.py" >"$state_dir/app-launcher.log" 2>&1 </dev/null &
