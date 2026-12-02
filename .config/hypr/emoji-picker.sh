#!/bin/sh
# Emoji picker (Super+period): search by name in fuzzel, copy to clipboard.
# The list is built once from Python's Unicode database and cached, so no
# extra package is needed. Delete the cache after a Python upgrade to pick up
# newer emoji.
set -eu
cache="${XDG_CACHE_HOME:-$HOME/.cache}/hypr/emoji.txt"
if [ ! -s "$cache" ]; then
    mkdir -p "$(dirname "$cache")"
    python3 -I - >"$cache" <<'PY'
import unicodedata
ranges = [(0x1F300, 0x1FAFF), (0x2600, 0x27BF), (0x1F000, 0x1F2FF), (0x2190, 0x21FF), (0x2B00, 0x2BFF)]
for lo, hi in ranges:
    for cp in range(lo, hi + 1):
        try:
            name = unicodedata.name(chr(cp))
        except ValueError:
            continue
        if unicodedata.category(chr(cp)) != "So":
            continue
        print(f"{chr(cp)}  {name.lower()}")
PY
fi
choice=$(fuzzel --dmenu --prompt 'Emoji: ' --width 50 <"$cache") || exit 0
emoji=${choice%%  *}
printf '%s' "$emoji" | wl-copy
notify-send -a Emoji -t 2000 "Copied $emoji" "Paste with Ctrl+V"
