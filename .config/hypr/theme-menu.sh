#!/bin/sh
# Theme switcher (Super+Shift+T).
#
# Lists the saved palettes ~/.config/theme/palette-<name>.toml by their
# `name =`, marks the active one, and on a pick copies it over palette.toml
# and runs theme-apply, which recolours and reloads the whole desktop.
#
# Safety: if palette.toml matches none of the saved palettes it holds unsaved
# edits, so it is copied to theme/backups/ before being replaced. Dated copies
# (palette-<name>-<YYYYMMDD>-<HHMMSS>.toml) are backups and are not listed. If
# theme-apply fails, the previous palette is put back and re-applied.
set -eu

dir="$HOME/.config/theme"
active="$dir/palette.toml"
log="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-panel/theme-menu.log"
mkdir -p "$(dirname "$log")"

osd() {
    if pgrep -u "$(id -u)" -x swayosd-server >/dev/null 2>&1; then
        swayosd-client --custom-message "$1" --custom-icon "$2" >/dev/null 2>&1 || true
    else
        notify-send -a theme -u low "$1" 2>/dev/null || true
    fi
}

# "<display name>\t<file>" for every saved, non-backup palette.
list=$(for f in "$dir"/palette-*.toml; do
    [ -f "$f" ] || continue
    case $(basename "$f") in
        *-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9].toml) continue ;;
    esac
    name=$(sed -n 's/^name *= *"\(.*\)"$/\1/p' "$f" | head -1)
    mark="  "
    cmp -s "$f" "$active" && mark="● "
    printf '%s%s\t%s\n' "$mark" "${name:-$(basename "$f" .toml)}" "$f"
done)

[ -n "$list" ] || { osd "No saved themes in $dir" dialog-warning-symbolic; exit 1; }

choice=$(printf '%s\n' "$list" | cut -f1 |
    fuzzel --dmenu --prompt 'Theme: ' --lines 10 --width 32 --index) || exit 0
file=$(printf '%s\n' "$list" | sed -n "$((choice + 1))p" | cut -f2)
[ -n "$file" ] || exit 0
cmp -s "$file" "$active" && exit 0          # already active

previous=$(mktemp)
cp -p -- "$active" "$previous"
saved_copy=no
for saved in $(printf '%s\n' "$list" | cut -f2); do
    if cmp -s "$saved" "$active"; then saved_copy=yes; fi
done
if [ "$saved_copy" = no ]; then
    mkdir -p "$dir/backups"
    cp -p -- "$active" "$dir/backups/palette.toml.$(date +%Y%m%d-%H%M%S)"
fi

name=$(printf '%s\n' "$list" | sed -n "$((choice + 1))p" | cut -f1 | sed 's/^..//')
osd "Applying $name…" preferences-desktop-theme-symbolic
cp -- "$file" "$active"
if "$dir/theme-apply" >>"$log" 2>&1; then
    osd "Theme: $name" preferences-desktop-theme-symbolic
else
    cp -p -- "$previous" "$active"
    "$dir/theme-apply" >>"$log" 2>&1 || true
    notify-send -a theme -u critical "Theme switch failed" \
        "$name could not be applied; kept the previous theme. See $log" 2>/dev/null || true
fi
rm -f -- "$previous"
