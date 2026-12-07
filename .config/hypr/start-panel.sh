#!/bin/sh
# Safe to run again from a terminal after installing the packages.
panel_state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-panel"
mkdir -p "$panel_state"

start_panel_app() {
    if ! command -v "$1" >/dev/null 2>&1; then
        printf 'Missing program: %s\n' "$1" >&2
        return
    fi
    if ! pgrep -u "$(id -u)" -x "$1" >/dev/null; then
        "$@" >"$panel_state/$1.log" 2>&1 &
    fi
}

start_waybar() (
    # Keep one supervisor per desktop session, including across config reloads.
    flock -n 9 || exit 0
    exec >"$panel_state/waybar.log" 2>&1
    display_socket="${XDG_RUNTIME_DIR:?}/${WAYLAND_DISPLAY:?}"
    while [ -S "$display_socket" ]; do
        if pgrep -u "$(id -u)" -x waybar >/dev/null; then
            sleep 2
            continue
        fi
        printf '\nStarting Waybar: %s\n' "$(date -Is)"
        # Discard stdout (Waybar's battery module spams status lines); keep stderr.
        waybar >/dev/null
        printf 'Waybar exited with status %s; retrying in 2 seconds\n' "$?"
        sleep 2
    done
) 9>"$panel_state/waybar-supervisor.lock"

start_panel_app swaync
# On-screen bars for volume, brightness and caps lock (swayosd-client calls
# from hyprland.lua and brightness.sh). Styled from swayosd/style.css.
start_panel_app swayosd-server
# Night light. Schedule lives in hypr/hyprsunset.conf; Super+Alt+N toggles it.
start_panel_app hyprsunset
# Low-battery notifications at 20% and 10% (single instance via flock).
sh "$HOME/.config/hypr/battery-alert.sh" >>"$panel_state/battery-alert.log" 2>&1 &

# Clipboard-history watcher backing SUPER+SHIFT+V. start_panel_app's pgrep -x
# guard matches on "wl-paste", so this starts at most one watcher per session
# even across config reloads. Gated on cliphist separately: start_panel_app only
# checks its first argument, and a watcher whose store command is missing would
# spew an error on every single clipboard change.
if command -v cliphist >/dev/null 2>&1; then
    start_panel_app wl-paste --watch cliphist store
else
    printf 'Missing program: cliphist (clipboard history disabled)\n' >&2
fi
# The user service keeps the wallpaper alive independently of the launcher shell.
systemctl --user start hypr-wallpaper.service
python3 "$HOME/.config/waybar/workspace-status.py" --init >>"$panel_state/workspaces.log" 2>&1
python3 "$HOME/.config/waybar/workspace-status.py" >>"$panel_state/workspaces.log" 2>&1 &
start_waybar &
start_panel_app nm-applet --indicator
start_panel_app blueman-applet

if ! pgrep -u "$(id -u)" -f "app-launcher\.py" >/dev/null 2>&1; then
    python3 "$HOME/.config/hypr/app-launcher.py" --daemon >"$panel_state/app-launcher.log" 2>&1 &
fi
