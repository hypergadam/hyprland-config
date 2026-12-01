#!/bin/sh
# Keep-awake toggle (Super+Shift+A, or click the Waybar eye icon).
#
# Holds a systemd "idle" inhibitor lock. hypridle honours it (it logs
# "systemd idle inhibit active"), so while it is held the 5-minute auto-lock
# and its screen blanking do not fire. Super+L still locks by hand, and
# closing the lid still suspends: only idle is blocked.
#
#   keep-awake.sh          toggle
#   keep-awake.sh status   JSON for the Waybar custom/keep-awake module
set -eu

pidfile="${XDG_RUNTIME_DIR:-/tmp}/keep-awake.pid"
waybar_signal=10

running() { [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; }

if [ "${1:-}" = status ]; then
    if running; then
        printf '{"text":"󰈈","tooltip":"Keep awake: on (auto-lock paused). Click to turn off.","class":"on"}\n'
    else
        printf '{"text":"󰈉","tooltip":"Keep awake: off. Click to stop auto-lock.","class":"off"}\n'
    fi
    exit 0
fi

osd() {
    if pgrep -u "$(id -u)" -x swayosd-server >/dev/null 2>&1; then
        swayosd-client --custom-message "$1" --custom-icon "$2" >/dev/null 2>&1 || true
    else
        notify-send -a keep-awake -u low "$1" 2>/dev/null || true
    fi
}

if running; then
    kill "$(cat "$pidfile")" 2>/dev/null || true
    rm -f "$pidfile"
    osd "Keep awake off" view-conceal-symbolic
else
    setsid systemd-inhibit --what=idle --who=keep-awake \
        --why="Keep awake toggled on" --mode=block sleep infinity \
        >/dev/null 2>&1 &
    echo $! >"$pidfile"
    osd "Keep awake on" view-reveal-symbolic
fi
pkill -RTMIN+"$waybar_signal" waybar 2>/dev/null || true
