#!/bin/sh
# Blank / restore the displays for the lock screen.
#
# Called only by hypridle's listener (see hypridle.conf). Splitting this out
# of lock.sh is what makes the wake reliable: blanking and restoring are now
# always paired on the same code path, instead of lock.sh blanking and
# nothing ever explicitly turning the panels back on.
#
# The flag file records what was blanked (and the old DDC brightness) so that
# "on" restores exactly that, and is a no-op on an ordinary keypress when
# nothing was blanked.
set -eu

FLAG="${XDG_RUNTIME_DIR:-/tmp}/hypr-screens-blanked"

# Why external monitors are dimmed over DDC instead of DPMS-off: putting the
# AOC to sleep makes it drop HDMI hotplug, so HDMI-A-1 vanishes and comes
# back ~2s later. Every window on it gets shuffled to eDP-1 and back, which
# killed WezTerm (both its X11 and Wayland frontends) and then crashed the
# wezterm mux server on reattach, losing the shells. The reconnect also
# counted as "activity", so hypridle woke the screens and looped. Backlight
# 0 over DDC looks dark but keeps the link up, so nothing gets disconnected.
# The laptop panel cannot hotplug, so it still gets a real DPMS off.

dpms() { hyprctl dispatch "hl.dsp.dpms({ action = \"$1\", monitor = \"$2\" })" >/dev/null; }

# "<connector> <i2c bus>" for every connected external output with DDC.
external_ddc() {
    for d in /sys/class/drm/card*-*; do
        conn=${d##*/card[0-9]-}
        case "$conn" in eDP-*|LVDS-*|DSI-*) continue ;; esac
        [ "$(cat "$d/status" 2>/dev/null)" = connected ] || continue
        bus=$(readlink "$d/ddc" 2>/dev/null) || continue
        echo "$conn ${bus##*i2c-}"
    done
}

internal_outputs() {
    hyprctl monitors | awk '/^Monitor (eDP|LVDS|DSI)-/ { print $2 }'
}

# Names of internal outputs currently reporting dpmsStatus: 0.
dark_internal() {
    hyprctl monitors all | awk '
        /^Monitor /     { name = $2 }
        /dpmsStatus: 0/ && name ~ /^(eDP|LVDS|DSI)-/ { print name }'
}

case "${1:-}" in
off)
    # Blank only while the lock screen is actually up, so an idle but
    # unlocked desktop never goes dark on you mid-read.
    #
    # "off wait" additionally waits a few seconds for hyprlock to appear, for
    # the caller that locks and blanks in one breath (the idle auto-lock
    # listener). `loginctl lock-session` returns before hyprlock has mapped,
    # so an unguarded check there would always lose the race and never blank.
    # The plain "off" path must NOT wait: it runs on every 3s of idle, and
    # lingering there would leave a sleeping process behind constantly.
    if [ "${2:-}" = "wait" ]; then
        i=0
        while [ "$i" -lt 10 ]; do
            pidof hyprlock >/dev/null 2>&1 && break
            sleep 0.5
            i=$((i + 1))
        done
    fi
    pidof hyprlock >/dev/null 2>&1 || exit 0
    [ -e "$FLAG" ] && exit 0
    : > "$FLAG"

    for m in $(internal_outputs); do
        dpms off "$m"
        echo "dpms $m" >> "$FLAG"
    done

    external_ddc | while read -r conn bus; do
        cur=$(ddcutil --bus "$bus" --brief getvcp 10 2>/dev/null | awk '{ print $4 }') || continue
        [ -n "$cur" ] || continue
        ddcutil --bus "$bus" --noverify setvcp 10 0 >/dev/null 2>&1 || continue
        echo "ddc $bus $cur" >> "$FLAG"
    done
    ;;
on)
    [ -e "$FLAG" ] || exit 0
    state=$(cat "$FLAG")
    rm -f "$FLAG"

    echo "$state" | while read -r kind a b; do
        case "$kind" in
        dpms) dpms on "$a" ;;
        ddc)  ddcutil --bus "$a" --noverify setvcp 10 "$b" >/dev/null 2>&1 || true ;;
        esac
    done

    # Retry any internal panel still dark (seen on this amdgpu after resume).
    i=0
    while [ "$i" -lt 6 ]; do
        sleep 2
        dark=$(dark_internal)
        [ -z "$dark" ] && exit 0
        for m in $dark; do dpms on "$m"; done
        i=$((i + 1))
    done
    ;;
*)
    echo "usage: ${0##*/} off [wait]|on" >&2
    exit 2
    ;;
esac
