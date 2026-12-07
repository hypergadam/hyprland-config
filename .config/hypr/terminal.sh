#!/bin/sh
# Super+Return: open a fresh, independent local WezTerm window.
#
# Each window runs in its own local process rather than sharing wezterm-mux-server:
# the unix mux domain had recurring Hyprland tiling bugs (new windows opening at
# 80x24, multi-tab windows getting stuck at half-width after closing a sibling,
# and WM_DELETE_WINDOW detaching every window at once). Because screen-blank.sh
# dims backlights rather than running DPMS-off, local windows survive locks
# cleanly while opening, tiling, resizing, and closing reliably.
unset WEZTERM_UNIX_SOCKET WEZTERM_PANE
# Drop Claude Code's session markers so shells opened via Super+Return never
# inherit CLAUDE_CODE_CHILD_SESSION=1 and skip saving transcripts.
unset CLAUDECODE AI_AGENT CLAUDE_PID CLAUDE_EFFORT
for v in $(env | sed -n 's/^\(CLAUDE_CODE_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$v"; done

exec wezterm start --always-new-process
