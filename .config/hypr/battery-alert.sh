#!/bin/sh
# Low-battery notifications, started from start-panel.sh. Warns once at 20%,
# again (critical, stays on screen) at 10%, and re-arms after charging.
# Leaves tuned-ppd on its default balanced profile on both AC and battery.
set -u
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/battery-alert.lock"
flock -n 9 || exit 0
bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
[ -n "$bat" ] || exit 0

warned=100
while :; do
    cap=$(cat "$bat/capacity" 2>/dev/null || echo 100)
    status=$(cat "$bat/status" 2>/dev/null || echo Unknown)
    if [ "$status" = Discharging ]; then
        if [ "$cap" -le 10 ] && [ "$warned" -gt 10 ]; then
            notify-send -a Battery -u critical -i battery-caution "Battery critical: ${cap}%" "Plug in the charger now."
            warned=10
        elif [ "$cap" -le 20 ] && [ "$warned" -gt 20 ]; then
            notify-send -a Battery -u normal -i battery-low "Battery low: ${cap}%" "Consider plugging in."
            warned=20
        fi
    else
        warned=100
    fi
    sleep 60
done
