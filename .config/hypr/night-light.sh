#!/bin/sh
# Night light toggle (Super+Alt+N), over hyprsunset's IPC.
#
# hyprsunset runs from start-panel.sh and follows the schedule in
# hyprsunset.conf; this flips it by hand. The schedule takes over again at
# its next switch time (7:00 off, 20:00 on).
set -eu

warm=4500   # keep in step with the evening profile in hyprsunset.conf

if ! pgrep -u "$(id -u)" -x hyprsunset >/dev/null 2>&1; then
    hyprsunset >/dev/null 2>&1 &
    sleep 1
fi

# hyprsunset cannot report whether it is warm: after `identity` it still
# answers the last temperature. So the last manual choice is kept in a state
# file, and trusted only if made after the schedule's most recent switch;
# otherwise the schedule decides (on from 20:00 to 7:00).
state="${XDG_RUNTIME_DIR:-/tmp}/night-light"
now=$(date +%s)
on_at=$(date -d 'today 20:00' +%s)
off_at=$(date -d 'today 07:00' +%s)
if [ "$now" -ge "$on_at" ]; then last_switch=$on_at; scheduled=on
elif [ "$now" -ge "$off_at" ]; then last_switch=$off_at; scheduled=off
else last_switch=$(date -d 'yesterday 20:00' +%s); scheduled=on
fi
is_on=$scheduled
if [ -f "$state" ] && [ "$(stat -c %Y "$state")" -ge "$last_switch" ]; then
    is_on=$(cat "$state")
fi

if [ "$is_on" = on ]; then
    echo off >"$state"
    hyprctl hyprsunset identity >/dev/null
    message="Night light off"
    icon=weather-clear-symbolic
else
    hyprctl hyprsunset temperature "$warm" >/dev/null
    echo on >"$state"
    message="Night light on (${warm}K)"
    icon=weather-clear-night-symbolic
fi

if pgrep -u "$(id -u)" -x swayosd-server >/dev/null 2>&1; then
    swayosd-client --custom-message "$message" --custom-icon "$icon" >/dev/null 2>&1 || true
else
    notify-send -a hyprsunset -u low "$message" 2>/dev/null || true
fi
