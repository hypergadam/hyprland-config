#!/bin/sh
# Reopen WezTerm's windows after unlock if the GUI died while locked.
#
# Run by hypridle's lock_cmd (and lock.sh's fallback) once hyprlock exits.
# Blanking the displays makes the AOC monitor drop off the bus, and the
# XWayland WezTerm GUI quits when its window ends up on no screen. The shells
# survive in wezterm-mux-server (see ~/.config/wezterm/wezterm.lua), so this
# just reattaches a GUI to them.
#
# A watcher, not a one-shot check: the GUI dies during the dpms-on modeset,
# which starts on the wake keypress and takes ~25s on this amdgpu, so it is
# often still running after unlock. A single check either saw the GUI still
# alive (and exited before it died) or relaunched it mid-modeset (and the new
# one died too). So keep watching until the displays have settled.
#
# "Panes left but no GUI" can only mean the GUI died: closing a window
# yourself closes its panes, so an empty mux is never reattached.
set -u

log="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-panel/reattach.log"
mkdir -p "$(dirname "$log")"
blank_flag="${XDG_RUNTIME_DIR:-/tmp}/hypr-screens-blanked"
unset WEZTERM_UNIX_SOCKET WEZTERM_PANE
# Drop Claude Code's session markers. If this runs from inside a Claude Code
# session, a mux server started here would pass CLAUDE_CODE_CHILD_SESSION=1 to
# every pane, and each `claude` opened there would skip saving its transcript.
unset CLAUDECODE AI_AGENT CLAUDE_PID CLAUDE_EFFORT
for v in $(env | sed -n 's/^\(CLAUDE_CODE_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$v"; done

say() { printf '%s %s\n' "$(date +%T)" "$*" >>"$log"; }

# --no-auto-start: without it, `wezterm cli` spawns a mux server (with a fresh
# shell) when none is running, so the first unlock after login "found" 1 pane
# and opened a stray terminal window for it.
panes() { wezterm cli --no-auto-start --prefer-mux list --format json 2>/dev/null | jq length 2>/dev/null || echo 0; }
monitors() { hyprctl monitors -j 2>/dev/null | jq length 2>/dev/null || echo 0; }

# Single instance: a second lock while one watcher runs needs no second one.
exec 8>"${XDG_RUNTIME_DIR:-/tmp}/wezterm-reattach.lock"
flock -n 8 || exit 0

say "unlock: DISPLAY=${DISPLAY:-unset} gui=$(pgrep -x wezterm-gui >/dev/null && echo up || echo down) panes=$(panes) monitors=$(monitors)"

stable=0
elapsed=0
while [ "$elapsed" -lt 90 ]; do
    pgrep -x wezterm-mux-ser >/dev/null 2>&1 || { say "no mux server, nothing to reattach"; exit 0; }

    if pgrep -x wezterm-gui >/dev/null 2>&1; then
        # GUI up, displays settled and nothing went wrong for 20s: done.
        if [ ! -e "$blank_flag" ] && [ "$(monitors)" -gt 0 ]; then
            stable=$((stable + 2))
            [ "$stable" -ge 20 ] && exit 0
        fi
    else
        stable=0
        n=$(panes)
        if [ "${n:-0}" -gt 0 ] && [ "$(monitors)" -gt 0 ]; then
            say "gui down with $n pane(s): reattaching"
            setsid -f wezterm connect unix >>"$log" 2>&1
            sleep 3
            elapsed=$((elapsed + 3))
            continue
        fi
    fi
    sleep 2
    elapsed=$((elapsed + 2))
done
say "watcher done after ${elapsed}s"
