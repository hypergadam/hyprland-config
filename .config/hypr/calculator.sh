#!/bin/sh
# Calculator (Super+equal): type an expression in fuzzel, get the result.
# Enter on the result copies it; typing a new expression keeps calculating.
# Uses bc -l: sqrt(x), sin s(x), cos c(x), atan a(x), ln l(x), exp e(x), ^ power.
set -eu
expr=$(printf '' | fuzzel --dmenu --prompt '= ' --lines 0) || exit 0
while [ -n "$expr" ]; do
    result=$(printf 'scale=10; %s\n' "$expr" | bc -l 2>&1 | tail -1 |
        sed -e '/\./ s/0*$//' -e 's/\.$//' -e 's/^\./0./' -e 's/^-\./-0./')
    next=$(printf '%s\n' "$result" | fuzzel --dmenu --prompt "$expr = " --width 50 --lines 1) || exit 0
    if [ "$next" = "$result" ]; then
        printf '%s' "$result" | wl-copy
        notify-send -a Calculator -t 2000 "Copied $result"
        exit 0
    fi
    expr=$next
done
