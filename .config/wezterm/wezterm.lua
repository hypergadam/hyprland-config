-- WezTerm configuration.
-- Colours come from ~/.config/theme/palette.toml via `theme-apply`, which
-- generates colors/palette.toml here. Zero hardcoded hex values in this file,
-- so switching themes (Super+Shift+T) recolours the entire terminal UI live.

local wezterm = require("wezterm")
local act = wezterm.action
local config = wezterm.config_builder()

-- Watch the generated palette so `theme-apply` triggers an immediate live reload.
local palette_path = wezterm.config_dir .. "/colors/palette.toml"
wezterm.add_to_config_reload_watch_list(palette_path)

-- Load semantic colours from the generated scheme for custom UI widgets.
local function load_palette()
    local ok, scheme = pcall(wezterm.color.load_scheme, palette_path)
    if not ok or type(scheme) ~= "table" then
        scheme = {}
    end
    local tb = scheme.tab_bar or {}
    local active_tab = tb.active_tab or {}
    local inactive_tab = tb.inactive_tab or {}
    local ansi = scheme.ansi or {}
    local brights = scheme.brights or {}

    return {
        bg          = scheme.background or "#081A1D",
        bg_dim      = tb.background or "#051518",
        bg_raised   = scheme.scrollbar_thumb or "#0D2D31",
        bg_selected = scheme.selection_bg or "#104C51",
        fg          = scheme.foreground or "#EEF2C8",
        fg_muted    = inactive_tab.fg_color or "#8FB8A8",
        accent      = active_tab.fg_color or scheme.cursor_border or "#3E9E8E",
        accent_dim  = brights[4] or scheme.cursor_bg or "#FEFEB1",
        accent_text = tb.background or "#051518",
        outline     = scheme.split or "#1E6B70",
        error       = ansi[2] or "#E56B6F",
        success     = brights[3] or "#7ED48C",
        warning     = ansi[4] or "#E8BE62",
        info        = ansi[7] or "#52C7B8",
        magenta     = ansi[6] or "#C589C9",
    }
end

local P = load_palette()

-- ============================================================================
-- Colour Scheme & Surface
-- ============================================================================

config.color_scheme = "Palette"

-- Translucent surface paired with Hyprland blur and squircle corners.
config.window_background_opacity = 0.88
config.window_padding = { left = 18, right = 18, top = 14, bottom = 12 }
config.window_decorations = "NONE"

-- Subtle dim on inactive split panes so the focused pane stands out cleanly.
config.inactive_pane_hsb = {
    saturation = 0.85,
    brightness = 0.78,
}

-- ============================================================================
-- Typography & Cursor
-- ============================================================================

local BASE_FONT_SIZE = 11.5

config.font = wezterm.font_with_fallback({
    {
        family = "JetBrains Mono",
        harfbuzz_features = { "calt=1", "clig=1", "liga=1" },
    },
    "0xProto Nerd Font",
    "Symbols Nerd Font Mono",
    "Noto Color Emoji",
})
config.font_size = BASE_FONT_SIZE
config.line_height = 1.12
config.underline_thickness = "1.5px"
config.underline_position = "-2px"

-- Smooth blinking bar cursor with eased transitions.
config.default_cursor_style = "BlinkingBar"
config.cursor_blink_rate = 550
config.cursor_blink_ease_in = "EaseOut"
config.cursor_blink_ease_out = "EaseOut"
config.cursor_thickness = "2px"

-- Match the 100Hz external monitor (HDMI-A-1) for fluid scrolling and animations.
config.max_fps = 100
config.animation_fps = 60

-- ============================================================================
-- Tab Bar & Command Palette (Synced with Palette)
-- ============================================================================

config.use_fancy_tab_bar = false
config.tab_bar_at_bottom = false
config.hide_tab_bar_if_only_one_tab = false
config.tab_max_width = 32
config.show_new_tab_button_in_tab_bar = false
config.status_update_interval = 1000

-- Subtle top breathing strip matching the tab bar background so pill caps
-- and tab labels never clip against Hyprland's rounded top edge.
config.window_frame = {
    border_top_height = "4px",
    border_top_color = P.bg_dim,
}

-- Styled command palette (Ctrl+Shift+P) & char selector (Ctrl+Shift+U).
config.command_palette_bg_color = P.bg_dim
config.command_palette_fg_color = P.fg
config.command_palette_font_size = 11.5
config.command_palette_rows = 14

config.char_select_bg_color = P.bg_dim
config.char_select_fg_color = P.fg
config.char_select_font_size = 12.0

-- Subtle visual flash instead of audio bell.
config.audible_bell = "Disabled"
config.visual_bell = {
    fade_in_function = "EaseIn",
    fade_in_duration_ms = 60,
    fade_out_function = "EaseOut",
    fade_out_duration_ms = 140,
    target = "BackgroundColor",
}
config.colors = {
    visual_bell = P.bg_raised,
    compose_cursor = P.warning,
    copy_mode_active_highlight_bg = { Color = P.accent },
    copy_mode_active_highlight_fg = { Color = P.accent_text },
    copy_mode_inactive_highlight_bg = { Color = P.bg_selected },
    copy_mode_inactive_highlight_fg = { Color = P.fg },
    quick_select_label_bg = { Color = P.accent },
    quick_select_label_fg = { Color = P.accent_text },
    quick_select_match_bg = { Color = P.bg_selected },
    quick_select_match_fg = { Color = P.accent_dim },
}

-- ============================================================================
-- Behaviour, Links & Scrolling
-- ============================================================================

config.scrollback_lines = 10000
config.enable_scroll_bar = false
config.check_for_updates = false
config.warn_about_missing_glyphs = false
config.window_close_confirmation = "NeverPrompt"

-- Never fight Hyprland's tiling layout when scaling or zooming fonts.
config.adjust_window_size_when_changing_font_size = false

-- Clickable URLs (default rules + localhost dev servers).
config.hyperlink_rules = wezterm.default_hyperlink_rules()
table.insert(config.hyperlink_rules, {
    regex = [[\bhttps?://(?:localhost|127\.0\.0\.1)(?::\d+)?(?:/[^\s"'<>)]*)?]],
    format = "$0",
})

-- ============================================================================
-- Hyprland XWayland & Mux Setup
-- ============================================================================

-- Run under XWayland instead of native Wayland so fractional-scale monitor
-- transitions cannot trigger a wl_surface protocol disconnect.
config.enable_wayland = false

-- NOTE: Do NOT use `config.dpi_by_screen` here. On Hyprland + XWayland,
-- `dpi_by_screen` causes WezTerm's initial X11 DPI recalculation to drop
-- Hyprland's first tiled ConfigureNotify, freezing the PTY at 80x24 until
-- manually re-tiled (Super+V twice). Instead, we scale `font_size` per
-- focused monitor cleanly below with `adjust_window_size_when_changing_font_size = false`.
local SCREEN_SCALE = {
    ["eDP-1"]    = 1.2,
    ["HDMI-A-1"] = 1.0,
}

local function sync_monitor_scale(window)
    if not wezterm.gui or not window:is_focused() then
        return
    end
    local screens = wezterm.gui.screens()
    local active = screens and screens.active
    if not active or not active.name then
        return
    end
    local target_size = BASE_FONT_SIZE * (SCREEN_SCALE[active.name] or 1.0)
    local overrides = window:get_config_overrides() or {}
    if overrides.font_size ~= target_size then
        overrides.font_size = target_size
        window:set_config_overrides(overrides)
    end
end

local function record_focused_window(window)
    if not window:is_focused() then
        return
    end
    local runtime = os.getenv("XDG_RUNTIME_DIR")
    local pid = wezterm.procinfo and wezterm.procinfo.pid and wezterm.procinfo.pid()
    if not runtime or not pid then
        return
    end
    local f = io.open(runtime .. "/wezterm/focused-win-" .. tostring(pid), "w")
    if f then
        f:write(tostring(window:window_id()))
        f:close()
    end
end

wezterm.on("window-focus-changed", function(window, _pane)
    record_focused_window(window)
    sync_monitor_scale(window)
end)

wezterm.on("window-resized", function(window, _pane)
    record_focused_window(window)
    sync_monitor_scale(window)
end)

-- Run local windows directly (no default unix mux server).
-- `wezterm-mux-server` ("unix" domain) has multiple Hyprland tiling bugs:
-- new mux windows stall at 80x24, multi-tab mux windows fail to expand back
-- to full width when a sibling window closes, and WM_DELETE_WINDOW detaches
-- the entire domain (closing every window). Since screen-blank.sh dims
-- backlights instead of DPMS-off, local windows stay alive across locks and
-- tile/resize/close cleanly.
config.unix_domains = { { name = "unix" } }

-- ============================================================================
-- Custom Floating Pill Tab Bar & Status Bar (Matches Waybar Aesthetic)
-- ============================================================================

local LEFT_CAP  = wezterm.nerdfonts.ple_left_half_circle_thick   -- 
local RIGHT_CAP = wezterm.nerdfonts.ple_right_half_circle_thick  -- 

local PROCESS_ICONS = {
    ["zsh"]        = "",
    ["bash"]       = "",
    ["fish"]       = "",
    ["sh"]         = "",
    ["nvim"]       = "",
    ["vim"]        = "",
    ["vi"]         = "",
    ["nano"]       = "󰏫",
    ["git"]        = "",
    ["lazygit"]    = "",
    ["docker"]     = "",
    ["podman"]     = "",
    ["kubectl"]    = "󱃾",
    ["k9s"]        = "󱃾",
    ["go"]         = "",
    ["node"]       = "",
    ["bun"]        = "",
    ["npm"]        = "",
    ["python"]     = "",
    ["python3"]    = "",
    ["cargo"]      = "",
    ["rustc"]      = "",
    ["ssh"]        = "󰣀",
    ["btop"]       = "󰄪",
    ["htop"]       = "󰄪",
    ["claude"]     = "󰚩",
    ["agy"]        = "󰚩",
    ["hyper"]      = "󰚩",
    ["noo"]        = "󰚩",
    ["zellij"]     = "",
    ["tmux"]       = "",
    ["dnf"]        = "",
    ["sudo"]       = "󰌋",
}

local function basename(path)
    if not path or path == "" then
        return ""
    end
    local clean = path:gsub("/+$", "")
    return clean:match("([^/]+)$") or clean
end

local function format_cwd(cwd_uri)
    if not cwd_uri then
        return nil
    end
    local path = type(cwd_uri) == "userdata" and cwd_uri.file_path or tostring(cwd_uri)
    if not path or path == "" then
        return nil
    end
    local home = os.getenv("HOME") or ""
    if home ~= "" and path == home then
        return "~"
    end
    if home ~= "" and path:sub(1, #home + 1) == home .. "/" then
        path = "~" .. path:sub(#home + 1)
    end
    local leaf = basename(path)
    return leaf ~= "" and leaf or path
end

local function tab_label(tab)
    local pane = tab.active_pane
    local proc = basename(pane.foreground_process_name or "")
    local icon = PROCESS_ICONS[proc:lower()] or ""

    -- Respect manual tab rename (`Leader ,`).
    if tab.tab_title and #tab.tab_title > 0 then
        return icon, tab.tab_title
    end

    -- For interactive shells, show the current folder name rather than "zsh".
    local is_shell = (proc == "" or proc == "zsh" or proc == "bash" or proc == "sh" or proc == "fish")
    if is_shell then
        local dir = format_cwd(pane.current_working_dir)
        if dir then
            return icon, dir
        end
    end

    local title = pane.title or ""
    if proc ~= "" and not is_shell then
        return icon, proc
    end
    if title ~= "" then
        return icon, title
    end
    return icon, "shell"
end

wezterm.on("format-tab-title", function(tab, _tabs, _panes, _cfg, hover, max_width)
    local edge_bg = P.bg_dim
    local pill_bg, pill_fg, idx_fg

    if tab.is_active then
        pill_bg = P.accent
        pill_fg = P.accent_text
        idx_fg  = P.accent_text
    elseif hover then
        pill_bg = P.bg_selected
        pill_fg = P.fg
        idx_fg  = P.accent_dim
    else
        pill_bg = P.bg_raised
        pill_fg = P.fg_muted
        idx_fg  = P.accent
    end

    local icon, title = tab_label(tab)
    local zoomed = tab.active_pane.is_zoomed and " 󰊓" or ""
    local index = tostring(tab.tab_index + 1)

    local budget = math.max(6, max_width - (#index + #zoomed + 7))
    if #title > budget then
        title = wezterm.truncate_right(title, budget - 1) .. "…"
    end

    return {
        { Background = { Color = edge_bg } },
        { Foreground = { Color = pill_bg } },
        { Text = " " .. LEFT_CAP },
        { Background = { Color = pill_bg } },
        { Foreground = { Color = idx_fg } },
        { Attribute = { Intensity = tab.is_active and "Bold" or "Normal" } },
        { Text = index .. " " },
        { Foreground = { Color = pill_fg } },
        { Text = icon .. " " .. title .. zoomed },
        { Attribute = { Intensity = "Normal" } },
        { Background = { Color = edge_bg } },
        { Foreground = { Color = pill_bg } },
        { Text = RIGHT_CAP },
    }
end)

local function add_pill(cells, edge_bg, pill_bg, icon, icon_fg, text, text_fg, bold)
    table.insert(cells, { Background = { Color = edge_bg } })
    table.insert(cells, { Foreground = { Color = pill_bg } })
    table.insert(cells, { Text = " " .. LEFT_CAP })
    table.insert(cells, { Background = { Color = pill_bg } })
    if icon and icon ~= "" then
        table.insert(cells, { Foreground = { Color = icon_fg } })
        table.insert(cells, { Attribute = { Intensity = bold and "Bold" or "Normal" } })
        table.insert(cells, { Text = icon .. " " })
    end
    table.insert(cells, { Foreground = { Color = text_fg } })
    table.insert(cells, { Attribute = { Intensity = bold and "Bold" or "Normal" } })
    table.insert(cells, { Text = text })
    table.insert(cells, { Attribute = { Intensity = "Normal" } })
    table.insert(cells, { Background = { Color = edge_bg } })
    table.insert(cells, { Foreground = { Color = pill_bg } })
    table.insert(cells, { Text = RIGHT_CAP })
end

wezterm.on("update-status", function(window, pane)
    local edge_bg = P.bg_dim

    -- Left status: active mode badge (only appears when Leader or a key table is active).
    local left = {}
    if window:leader_is_active() then
        add_pill(left, edge_bg, P.warning, "󰌌", P.accent_text, "LEADER", P.accent_text, true)
    else
        local key_table = window:active_key_table()
        if key_table == "resize_pane" then
            add_pill(left, edge_bg, P.magenta, "󰩨", P.accent_text, "RESIZE", P.accent_text, true)
        elseif key_table == "copy_mode" then
            add_pill(left, edge_bg, P.info, "󰆏", P.accent_text, "COPY", P.accent_text, true)
        elseif key_table == "search_mode" then
            add_pill(left, edge_bg, P.accent_dim, "󰍉", P.accent_text, "SEARCH", P.accent_text, true)
        elseif key_table then
            add_pill(left, edge_bg, P.accent, "󰌌", P.accent_text, key_table:upper(), P.accent_text, true)
        end
    end
    window:set_left_status(wezterm.format(left))

    -- Right status: current folder pill + mux/workspace pill.
    local right = {}
    local ok_cwd, cwd_uri = pcall(function() return pane:get_current_working_dir() end)
    local cwd_name = ok_cwd and format_cwd(cwd_uri) or nil
    if cwd_name then
        add_pill(right, edge_bg, P.bg_raised, "󰉋", P.info, cwd_name, P.fg, false)
    end

    local workspace = window:active_workspace()
    local domain = ""
    local ok_dom, dom_name = pcall(function() return pane:get_domain_name() end)
    if ok_dom and dom_name then
        domain = dom_name
    end
    local ctx_label = (workspace and workspace ~= "default") and workspace or ((domain ~= "" and domain ~= "local") and domain or "wezterm")
    add_pill(right, edge_bg, P.bg_selected, "󰆍", P.accent_dim, ctx_label, P.fg, false)

    table.insert(right, { Background = { Color = edge_bg } })
    table.insert(right, { Text = " " })
    window:set_right_status(wezterm.format(right))
end)

-- ============================================================================
-- Keybindings & Mouse
-- ============================================================================

-- Leader key: Ctrl+A (press Ctrl+A twice to send literal Ctrl+A to the shell).
config.leader = { key = "a", mods = "CTRL", timeout_milliseconds = 1500 }

config.keys = {
    -- Send literal Ctrl+A through to the shell/vim when pressed twice.
    { key = "a", mods = "LEADER|CTRL", action = act.SendKey({ key = "a", mods = "CTRL" }) },

    -- Splits (both Leader-style and direct shortcuts).
    { key = "|", mods = "LEADER|SHIFT", action = act.SplitHorizontal({ domain = "CurrentPaneDomain" }) },
    { key = "-", mods = "LEADER",       action = act.SplitVertical({ domain = "CurrentPaneDomain" }) },
    { key = "d", mods = "CTRL|SHIFT",   action = act.SplitHorizontal({ domain = "CurrentPaneDomain" }) },
    { key = "e", mods = "CTRL|SHIFT",   action = act.SplitVertical({ domain = "CurrentPaneDomain" }) },

    -- Pane zoom & close.
    { key = "z", mods = "LEADER", action = act.TogglePaneZoomState },
    { key = "x", mods = "LEADER", action = act.CloseCurrentPane({ confirm = true }) },

    -- Pane focus: Alt+Arrows (no leader) and Leader+hjkl.
    { key = "LeftArrow",  mods = "ALT",    action = act.ActivatePaneDirection("Left") },
    { key = "RightArrow", mods = "ALT",    action = act.ActivatePaneDirection("Right") },
    { key = "UpArrow",    mods = "ALT",    action = act.ActivatePaneDirection("Up") },
    { key = "DownArrow",  mods = "ALT",    action = act.ActivatePaneDirection("Down") },
    { key = "h",          mods = "LEADER", action = act.ActivatePaneDirection("Left") },
    { key = "j",          mods = "LEADER", action = act.ActivatePaneDirection("Down") },
    { key = "k",          mods = "LEADER", action = act.ActivatePaneDirection("Up") },
    { key = "l",          mods = "LEADER", action = act.ActivatePaneDirection("Right") },

    -- Interactive pane resize mode (Leader r -> hjkl/arrows, Esc to exit).
    {
        key = "r",
        mods = "LEADER",
        action = act.ActivateKeyTable({ name = "resize_pane", one_shot = false }),
    },

    -- Tabs: create, cycle, and interactive rename.
    { key = "c", mods = "LEADER", action = act.SpawnTab("CurrentPaneDomain") },
    { key = "n", mods = "LEADER", action = act.ActivateTabRelative(1) },
    { key = "p", mods = "LEADER", action = act.ActivateTabRelative(-1) },
    {
        key = ",",
        mods = "LEADER",
        action = act.PromptInputLine({
            description = wezterm.format({
                { Attribute = { Intensity = "Bold" } },
                { Foreground = { Color = P.accent } },
                { Text = "Rename tab:" },
            }),
            action = wezterm.action_callback(function(window, _pane, line)
                if line then
                    window:active_tab():set_title(line)
                end
            end),
        }),
    },

    -- Copy mode, quick select, and quick-open URLs.
    { key = "[", mods = "LEADER",     action = act.ActivateCopyMode },
    { key = " ", mods = "CTRL|SHIFT", action = act.QuickSelect },
    {
        key = "o",
        mods = "CTRL|SHIFT",
        action = act.QuickSelectArgs({
            label = "open url",
            patterns = { "https?://\\S+" },
            action = wezterm.action_callback(function(window, pane)
                local url = window:get_selection_text_for_pane(pane)
                if url and #url > 0 then
                    wezterm.open_with(url)
                end
            end),
        }),
    },
}

-- Alt+1..9 to jump directly to tabs 1..9.
for i = 1, 9 do
    table.insert(config.keys, {
        key = tostring(i),
        mods = "ALT",
        action = act.ActivateTab(i - 1),
    })
end

config.key_tables = {
    resize_pane = {
        { key = "h",          action = act.AdjustPaneSize({ "Left", 3 }) },
        { key = "j",          action = act.AdjustPaneSize({ "Down", 3 }) },
        { key = "k",          action = act.AdjustPaneSize({ "Up", 3 }) },
        { key = "l",          action = act.AdjustPaneSize({ "Right", 3 }) },
        { key = "LeftArrow",  action = act.AdjustPaneSize({ "Left", 3 }) },
        { key = "DownArrow",  action = act.AdjustPaneSize({ "Down", 3 }) },
        { key = "UpArrow",    action = act.AdjustPaneSize({ "Up", 3 }) },
        { key = "RightArrow", action = act.AdjustPaneSize({ "Right", 3 }) },
        { key = "Escape",     action = "PopKeyTable" },
        { key = "Enter",      action = "PopKeyTable" },
        { key = "q",          action = "PopKeyTable" },
    },
}

-- Ctrl+Click opens links; plain click selects without accidental browser launches.
config.mouse_bindings = {
    {
        event = { Up = { streak = 1, button = "Left" } },
        mods = "NONE",
        action = act.CompleteSelection("ClipboardAndPrimarySelection"),
    },
    {
        event = { Up = { streak = 1, button = "Left" } },
        mods = "CTRL",
        action = act.OpenLinkAtMouseCursor,
    },
    {
        event = { Down = { streak = 1, button = "Left" } },
        mods = "CTRL",
        action = act.Nop,
    },
}

return config
