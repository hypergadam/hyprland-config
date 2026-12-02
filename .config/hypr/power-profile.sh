#!/bin/sh
# Power profile switcher (Super+Shift+P, or click the Waybar icon).
# Talks to tuned-ppd over the power-profiles-daemon D-Bus API, since
# Fedora ships tuned-ppd without powerprofilesctl.
#   power-profile.sh          pick from a fuzzel menu
#   power-profile.sh next     cycle power-saver -> balanced -> performance
set -eu
obj="net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile"
# shellcheck disable=SC2086
current=$(busctl --system get-property $obj | awk -F'"' '{ print $2 }')

case "${1:-}" in
next)
    case "$current" in
    power-saver) new=balanced ;;
    balanced)    new=performance ;;
    *)           new=power-saver ;;
    esac ;;
*)
    new=$(printf 'power-saver\nbalanced\nperformance\n' |
        fuzzel --dmenu --prompt "Power ($current): " --lines 3 --width 30) || exit 0 ;;
esac
[ -n "$new" ] && [ "$new" != "$current" ] || exit 0
# shellcheck disable=SC2086
busctl --system set-property $obj s "$new"

case "$new" in
power-saver) icon=battery-profile-powersave ;;
performance) icon=battery-profile-performance ;;
*)           icon=battery-profile-balanced ;;
esac
if pgrep -u "$(id -u)" -x swayosd-server >/dev/null 2>&1; then
    swayosd-client --custom-message "Power: $new" --custom-icon "$icon" >/dev/null 2>&1 || true
else
    notify-send -a Power -i "$icon" -t 2000 "Power profile: $new"
fi
