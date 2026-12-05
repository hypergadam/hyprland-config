#!/bin/sh
# Blank / restore the displays for the lock screen.
#
# Called by hypridle listeners and after_sleep_cmd (see hypridle.conf).
# Uses backlight-0 on internal panels (brightnessctl) and DDC backlight-0 on
# external monitors instead of DPMS-off: on this AMD HawkPoint DCN 3.1.4 GPU,
# DPMS-off while locked triggered ~25s modesets, CRTC flip_done timeouts, and
# unrecoverable SMU/gfxoff hangs that locked out the session. Real power
# savings are handled by hypridle's suspend timeout (systemctl suspend).
#
# Serialised with flock so concurrent on-resume hooks from multiple hypridle
# listeners can never race on the flag file or display commands.
set -eu

RUNTIME="${XDG_RUNTIME_DIR:-/tmp}"
FLAG="$RUNTIME/hypr-screens-blanked"
LOCK="$RUNTIME/hypr-screens-blank.lock"

dpms() { hyprctl dispatch "hl.dsp.dpms({ action = \"$1\", monitor = \"$2\" })" >/dev/null 2>&1 || true; }

# "<connector> <i2c bus>" for every connected external output with DDC.
external_ddc() {
    for d in /sys/class/drm/card*-*; do
        [ -e "$d" ] || continue
        conn=${d##*/card[0-9]-}
        case "$conn" in eDP-*|LVDS-*|DSI-*) continue ;; esac
        [ "$(cat "$d/status" 2>/dev/null)" = connected ] || continue
        bus=$(readlink "$d/ddc" 2>/dev/null) || continue
        echo "$conn ${bus##*i2c-}"
    done
}

# Sysfs backlight device names for internal panels (e.g. "amdgpu_bl1").
internal_backlights() {
    for dev in /sys/class/backlight/*; do
        [ -e "$dev" ] || continue
        basename "$dev"
    done
}

# Names of internal outputs currently reporting dpmsStatus: 0.
dark_internal() {
    hyprctl monitors all 2>/dev/null | awk '
        /^Monitor /     { name = $2 }
        /dpmsStatus: 0/ && name ~ /^(eDP|LVDS|DSI)-/ { print name }'
}

restore_from_flag() {
    [ -e "$FLAG" ] || return 0
    state=$(cat "$FLAG")
    rm -f "$FLAG"

    echo "$state" | while read -r kind a b; do
        case "$kind" in
        bl)
            # Never restore to 0 (completely dark); fall back to 15% if saved as 0.
            if [ "${b:-0}" -gt 0 ] 2>/dev/null; then
                brightnessctl -q -d "$a" set "$b" >/dev/null 2>&1 || true
            else
                brightnessctl -q -d "$a" set 15% >/dev/null 2>&1 || true
            fi
            ;;
        dpms) dpms on "$a" ;;
        ddc)  ddcutil --bus "$a" --noverify setvcp 10 "$b" >/dev/null 2>&1 || true ;;
        esac
    done
}

case "${1:-}" in
off)
    # Wait outside the lock for hyprlock to map (used by idle auto-lock).
    if [ "${2:-}" = "wait" ]; then
        i=0
        while [ "$i" -lt 10 ]; do
            pidof hyprlock >/dev/null 2>&1 && break
            sleep 0.5
            i=$((i + 1))
        done
    fi
    pidof hyprlock >/dev/null 2>&1 || exit 0

    exec 9>"$LOCK"
    flock 9

    pidof hyprlock >/dev/null 2>&1 || exit 0
    [ -e "$FLAG" ] && exit 0
    : > "$FLAG"

    for dev in $(internal_backlights); do
        cur=$(brightnessctl -d "$dev" g 2>/dev/null || true)
        case "${cur:-}" in
        ''|*[!0-9]*) continue ;;
        esac
        if [ "$cur" -gt 0 ]; then
            echo "bl $dev $cur" >> "$FLAG"
            brightnessctl -q -d "$dev" set 0 >/dev/null 2>&1 || true
        fi
    done

    external_ddc | while read -r conn bus; do
        cur=$(ddcutil --bus "$bus" --brief getvcp 10 2>/dev/null | awk '{ print $4 }') || continue
        [ -n "$cur" ] || continue
        ddcutil --bus "$bus" --noverify setvcp 10 0 >/dev/null 2>&1 || continue
        echo "ddc $bus $cur" >> "$FLAG"
    done
    ;;
on)
    force="${2:-}"
    # Fast path for ordinary keypresses when nothing was blanked.
    if [ "$force" != "force" ] && [ ! -e "$FLAG" ]; then
        exit 0
    fi

    exec 9>"$LOCK"
    flock 9

    restore_from_flag

    if [ "$force" = "force" ]; then
        # After suspend resume: ensure DPMS is on and internal panel isn't stuck at 0.
        hyprctl dispatch 'hl.dsp.dpms({ action = "on" })' >/dev/null 2>&1 || true
        for dev in $(internal_backlights); do
            cur=$(brightnessctl -d "$dev" g 2>/dev/null || echo 1)
            if [ "${cur:-1}" -eq 0 ] 2>/dev/null; then
                brightnessctl -q -d "$dev" set 30% >/dev/null 2>&1 || true
            fi
        done
        for m in $(dark_internal); do
            dpms on "$m"
        done
    fi
    ;;
*)
    echo "usage: ${0##*/} off [wait]|on [force]" >&2
    exit 2
    ;;
esac
