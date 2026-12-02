#!/bin/sh
# Screen zoom around the cursor (Super+Ctrl+scroll, Super+Ctrl+0 resets).
#   zoom.sh in | out | reset
# Uses `hyprctl eval` because this config is Lua: `hyprctl keyword` does not
# apply here. The zoomFactor animation in hyprland.lua smooths each step.
set -eu
cur=$(hyprctl getoption cursor:zoom_factor | awk '/float:/ { print $2 }')
case "${1:-}" in
in)    new=$(awk -v z="$cur" 'BEGIN { z *= 1.25; if (z > 8) z = 8; print z }') ;;
out)   new=$(awk -v z="$cur" 'BEGIN { z /= 1.25; if (z < 1.05) z = 1; print z }') ;;
reset) new=1 ;;
*)     echo "usage: ${0##*/} in|out|reset" >&2; exit 2 ;;
esac
hyprctl eval "hl.config({ cursor = { zoom_factor = $new } })" >/dev/null
