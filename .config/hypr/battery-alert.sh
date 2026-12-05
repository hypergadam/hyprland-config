#!/bin/sh
# Low-battery notifications and automatic power-profile switching, started from
# start-panel.sh. Warns once at 20%, again (critical) at 10%, and re-arms after
# charging. Also switches tuned-ppd to power-saver when transitioning onto
# battery and back to balanced when AC is plugged in (manual Super+Shift+P
# overrides are preserved until the AC state changes).
set -u
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/battery-alert.lock"
flock -n 9 || exit 0
bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
[ -n "$bat" ] || exit 0

set_power_profile() {
    busctl --system set-property \
        net.hadess.PowerProfiles /net/hadess/PowerProfiles \
        net.hadess.PowerProfiles ActiveProfile s "$1" >/dev/null 2>&1 || true
}

warned=100
last_on_battery=""
while :; do
    cap=$(cat "$bat/capacity" 2>/dev/null || echo 100)
    status=$(cat "$bat/status" 2>/dev/null || echo Unknown)
    if [ "$status" = Discharging ]; then
        if [ "$last_on_battery" != "1" ]; then
            set_power_profile power-saver
            last_on_battery=1
        fi
        if [ "$cap" -le 10 ] && [ "$warned" -gt 10 ]; then
            notify-send -a Battery -u critical -i battery-caution "Battery critical: ${cap}%" "Plug in the charger now."
            warned=10
        elif [ "$cap" -le 20 ] && [ "$warned" -gt 20 ]; then
            notify-send -a Battery -u normal -i battery-low "Battery low: ${cap}%" "Consider plugging in."
            warned=20
        fi
    elif [ "$status" != Unknown ]; then
        if [ "$last_on_battery" = "1" ]; then
            set_power_profile balanced
        fi
        last_on_battery=0
        warned=100
    fi
    sleep 60
done
