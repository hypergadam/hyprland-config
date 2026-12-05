-- WezTerm configuration.
-- Colours come from ~/.config/theme/palette.toml via `theme-apply`, which
-- generates colors/palette.toml here. This file is yours to hand-edit.

local wezterm = require("wezterm")
local config = wezterm.config_builder()

-- Generated scheme (see colors/palette.toml)
config.color_scheme = "Palette"

-- Typography
config.font = wezterm.font_with_fallback({
    "JetBrains Mono",
    "0xProto Nerd Font",
    "Symbols Nerd Font Mono",
    "Noto Color Emoji",
})
config.font_size = 11.5
config.line_height = 1.1

-- Surface: matches the Hyprland window treatment and translucent Nature aesthetic
config.window_background_opacity = 0.88
config.window_padding = { left = 16, right = 16, top = 14, bottom = 12 }
config.window_decorations = "NONE"

-- Tab bar: slim, themed by the generated scheme
config.use_fancy_tab_bar = false
config.tab_bar_at_bottom = false
config.hide_tab_bar_if_only_one_tab = true
config.tab_max_width = 28
config.show_new_tab_button_in_tab_bar = false

-- Behaviour
config.scrollback_lines = 10000
config.enable_scroll_bar = false
config.audible_bell = "Disabled"
config.check_for_updates = false
config.warn_about_missing_glyphs = false

-- Run under XWayland instead of native Wayland. Native Wayland WezTerm gets
-- killed by Hyprland when the lock screen blanks the displays: HDMI drops,
-- the window moves to eDP-1 (scale 1.2), WezTerm submits a buffer size that
-- is invalid at that fractional scale ("Protocol error 2 on wl_surface"),
-- and Hyprland disconnects it. XWayland windows are scaled by Hyprland, so
-- WezTerm never sees the fractional scale and survives Super+L.
config.enable_wayland = false

-- Hyprland sets xwayland.force_zero_scaling, so XWayland windows are not
-- upscaled on the 1.2-scale laptop panel. Give WezTerm that scale as DPI
-- (96 * 1.2) so text stays the same size it was under native Wayland.
config.dpi_by_screen = {
    ["eDP-1"]    = 115.2,
    ["HDMI-A-1"] = 96,
}

-- Keep the shells in a separate mux server, not in the GUI process.
-- The lock screen still kills the GUI: blanking puts the AOC monitor to sleep,
-- it drops hotplug, the window is briefly "not in any screen", and the X11
-- frontend terminates. With the panes living in wezterm-mux-server that only
-- costs the window -- hypr/wezterm-reattach.sh reopens it on unlock, and
-- Super+Return also brings every surviving tab back.
config.unix_domains = { { name = "unix" } }
config.default_gui_startup_args = { "connect", "unix" }

return config
