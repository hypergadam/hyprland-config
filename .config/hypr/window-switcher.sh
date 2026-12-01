#!/bin/sh
# Window switcher (Alt+Tab): every open window on every monitor and
# workspace, most recently used first, in fuzzel. Type to filter by app or
# title; Enter jumps to the window (switching workspace/monitor as needed).
#
# The current window is listed last, so Alt+Tab then Enter goes straight to
# the previous window, as on other desktops.
set -eu

tab=$(printf '\t')

# "<label>\t<address>", ordered by focus history (0 = current -> moved last).
windows=$(hyprctl clients -j | jq -r '
    map(select(.mapped and .title != ""))
    | sort_by(if .focusHistoryID == 0 then 1e9 else .focusHistoryID end)
    | .[]
    # App name from the class: last dotted part, skipping generic tails
    # (com.mattermost.Desktop -> mattermost, org.telegram.desktop -> telegram).
    | (.class | split(".") | map(select(. != ""))
        | (map(select(ascii_downcase | IN("desktop", "app", "client", "gtk") | not)) | last)
          // last // "app") as $app
    | (if (.workspace.name | startswith("special:")) then "scratch"
       else "ws " + .workspace.name end) as $ws
    | "\(($ws + "         ")[0:9])\(($app + "                ")[0:16])  \(.title | .[0:70])\t\(.address)"')

[ -n "$windows" ] || exit 0

choice=$(printf '%s\n' "$windows" | cut -f1 |
    fuzzel --dmenu --index --prompt 'Window: ' --width 80 --lines 12) || exit 0
address=$(printf '%s\n' "$windows" | sed -n "$((choice + 1))p" | cut -d"$tab" -f2)
[ -n "$address" ] || exit 0

hyprctl dispatch "hl.dsp.focus({ window = \"address:$address\" })" >/dev/null
