#!/bin/sh
# Super+Return: open a WezTerm window whose shell lives in the mux server.
#
# With a GUI already running, ask it for a new window in the "unix" domain.
# Without one, `wezterm connect unix` starts a GUI that reattaches every shell
# still alive in the mux (e.g. after the lock screen killed the GUI), or opens
# a fresh one if there are none.
#
# Two traps this avoids:
# - `wezterm cli` with no GUI socket falls back to the mux server's socket.
#   `spawn --domain-name unix` sent there makes the mux server attach to
#   *itself*, mirroring every pane into ghost windows (tty-less btop copies
#   at shrinking sizes). So only ever talk to a GUI socket, by explicit path.
# - Two presses while no GUI is up start two GUIs, each mirroring all windows.
#   A lock serialises presses until the first GUI has published its socket.
unset WEZTERM_UNIX_SOCKET WEZTERM_PANE
# Drop Claude Code's session markers. If this runs from inside a Claude Code
# session, a mux server started here would pass CLAUDE_CODE_CHILD_SESSION=1 to
# every pane, and each `claude` opened there would skip saving its transcript.
unset CLAUDECODE AI_AGENT CLAUDE_PID CLAUDE_EFFORT
for v in $(env | sed -n 's/^\(CLAUDE_CODE_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$v"; done
dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/wezterm"

gui_sock() {
    for pid in $(pgrep -x wezterm-gui); do
        [ -S "$dir/gui-sock-$pid" ] && { echo "$dir/gui-sock-$pid"; return 0; }
    done
    return 1
}

mkdir -p "$dir"
exec 8>"$dir/terminal.lock"
flock -w 10 8

# A GUI that is still starting has not created its socket yet: wait for it.
i=0
while pgrep -x wezterm-gui >/dev/null 2>&1 && ! gui_sock >/dev/null && [ "$i" -lt 30 ]; do
    sleep 0.1; i=$((i + 1))
done

if sock=$(gui_sock); then
    WEZTERM_UNIX_SOCKET="$sock" wezterm cli spawn --new-window --domain-name unix >/dev/null 2>&1 && exit 0
fi

# No reachable GUI: start one (lock fd closed so it is not held forever),
# then keep the lock until its socket exists so a second press reuses it.
setsid -f wezterm connect unix 8>&- >/dev/null 2>&1
i=0
while ! gui_sock >/dev/null && [ "$i" -lt 50 ]; do
    sleep 0.1; i=$((i + 1))
done
