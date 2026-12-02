#!/bin/sh
# Super+Return: open a WezTerm window whose shell lives in the mux server.
#
# With a GUI already running, ask it for a new window in the "unix" domain.
# Without one, `wezterm connect unix` starts a GUI that reattaches every shell
# still alive in the mux (e.g. after the lock screen killed the GUI), or opens
# a fresh one if there are none. Plain `wezterm connect unix` while a GUI is
# running would instead start a second GUI mirroring all existing windows.
unset WEZTERM_UNIX_SOCKET WEZTERM_PANE
if pgrep -x wezterm-gui >/dev/null 2>&1 &&
    wezterm cli spawn --new-window --domain-name unix >/dev/null 2>&1; then
    exit 0
fi
exec wezterm connect unix
