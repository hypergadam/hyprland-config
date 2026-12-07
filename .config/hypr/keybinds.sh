#!/bin/sh
# Keybind cheat sheet (Super+/).
#
# Reads the live binds from Hyprland (hyprctl binds -j) and lists them in
# fuzzel, so the sheet can never drift from the config: every hl.bind in
# hyprland.lua carries a `description`, which is what is shown here. A bind
# without one falls back to its dispatcher name. Type to filter; Enter or
# Escape closes. Lid switches are hidden, being events rather than keys.
set -eu

hyprctl binds -j | jq -r '
    def mods:
        [ (if . / 64 % 2 >= 1 then "Super" else empty end),
          (if . /  4 % 2 >= 1 then "Ctrl"  else empty end),
          (if . /  8 % 2 >= 1 then "Alt"   else empty end),
          (if .      % 2 >= 1 then "Shift" else empty end) ];
    def keyname:
        { "mouse:272": "Left drag", "mouse:273": "Right drag",
          "mouse_down": "Scroll down", "mouse_up": "Scroll up",
          "slash": "/", "space": "Space", "Return": "Enter", "TAB": "Tab",
          "left": "Left", "right": "Right", "up": "Up", "down": "Down" }[.]
        // (sub("^XF86"; "") );
    .[]
    | select(.key | startswith("switch:") | not)
    | ({ "87": "KP_1", "88": "KP_2", "89": "KP_3",
         "83": "KP_4", "84": "KP_5", "85": "KP_6",
         "79": "KP_7", "80": "KP_8", "81": "KP_9",
         "90": "KP_0" }[(.keycode | tostring)] // ("code:" + (.keycode | tostring))) as $kp
    | ((.modmask | floor | mods) + [if .key != "" then (.key | keyname) else $kp end] | join("+")) as $combo
    | "\($combo)\t\(if .description != "" then .description else .dispatcher end)"
' | sort -t "$(printf '\t')" -k1,1 |
    awk -F '\t' '{ printf "%-24s %s\n", $1, $2 }' |
    fuzzel --dmenu --prompt 'Keys: ' --width 60 --lines 20 >/dev/null || true
