# Hyprland dotfiles

My Hyprland Lua configuration, Waybar panels, Fuzzel launcher, lock screen,
and desktop helper scripts. Configuration files retain their paths under `.config/`.

## Update before committing

Edit the live files in `~/.config/`, then run:

```sh
cd ~/Desktop/code/personal/hyprland-dotfiles
./sync.sh
git diff
```

`sync.sh` copies the selected files from `${XDG_CONFIG_HOME:-$HOME/.config}`
into this folder. It overwrites the saved copies; it does not install files,
commit, or push. Backups, logs, and generated workspace state are excluded.
It also copies the Apidog application launcher from
`${XDG_DATA_HOME:-$HOME/.local/share}/applications/apidog.desktop` and the
WezTerm launcher override `org.wezfurlong.wezterm.desktop` from the same folder.
Future assistant changes to these live files should also run this command.

Colour is the exception: never hand-edit a generated `colors.*` file. Edit
`~/.config/theme/palette.toml`, run `theme-apply`, then `./sync.sh`. See
**Theming**.

## Programs used

- Hyprland with Lua configuration support, Hyprlock, Waybar, Python 3
- PyGObject, GTK 4, GTK4 Layer Shell, libadwaita and libnm introspection (Fedora:
  `python3-gobject`, `gtk4`, `gtk4-layer-shell`, `libadwaita`, `NetworkManager-libnm`),
  plus `nmcli` for connection actions
- Two-pane `Super+Space` application launcher (`hypr/app-launcher.py` /
  `hypr/app-launcher.sh`), running as a resident `SIGUSR1`-toggled layer-shell
  daemon started by `start-panel.sh`, showing the active theme wallpaper beside
  a palette-themed app list (Fuzzel remains used for dmenu menus)
- Terminal welcome banner (`.local/bin/sysinfo`, Fedora ASCII logo + system
  info) and Starship pill prompt (`starship.toml` with Fedora badge)
- `flock` (util-linux), used to prevent duplicate Waybar supervisors
- `swaybg`, used to display the wallpaper on every monitor
- Fuzzel, WezTerm, kitty, Dolphin
- systemd user services, `dbus-update-activation-environment`,
  `xdg-desktop-portal`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`,
  `xdg-desktop-portal-kde` (file dialogs), `plasma-integration` (Qt theming)
- `papirus-icon-theme` (source of the palette-coloured folder icons that
  `theme-apply` writes to `~/.local/share/icons/Palette`)
- SwayNotificationCenter (`swaync`), NetworkManager applet and connection editor,
  Blueman
- WirePlumber (`wpctl`), `kcmshell6 kcm_pulseaudio`, `brightnessctl`, `ddcutil`
  (DDC/CI brightness on external monitors), `playerctl`
- `grim`, `slurp`, `wl-copy`, `notify-send`, `xdg-user-dir`
- `hyprpicker` (colour picker on Super+Shift+C; Fedora: from the
  `nett00n/hyprland` COPR)
- `swayosd` (on-screen volume / brightness / caps-lock bar, themed from the
  palette via `swaync/colors.css`), `satty` (screenshot editor on
  Super+Print), `hyprsunset` (night light 20:00-7:00, toggle Super+Alt+N),
  `jq` (keybind cheat sheet on Super+/) -- all from Fedora / the
  `nett00n/hyprland` COPR
- Menus in fuzzel: theme switcher on Super+Shift+T (copies a saved
  `theme/palette-<name>.toml` over `palette.toml`, backing up unsaved edits,
  then runs `theme-apply`), window switcher on Alt+Tab
- Keep-awake on Super+Shift+A or the Waybar eye icon: a `systemd-inhibit`
  idle lock that hypridle honours, pausing auto-lock and blanking
- Screen zoom around the cursor: Super+Ctrl+scroll or Super+Ctrl+=/-, reset
  with Super+Ctrl+0 (`hypr/zoom.sh`, via `hyprctl eval`)
- Emoji picker on Super+. (fuzzel; the list is built once from Python's
  Unicode database into `~/.cache/hypr/emoji.txt`, picked emoji goes to the
  clipboard) and calculator on Super+= (fuzzel + `bc -l`; Enter on the result
  copies it)
- Power profiles: Waybar `power-profiles-daemon` module (click to cycle,
  right-click for a menu) and Super+Shift+P (`hypr/power-profile.sh`). Fedora
  provides the D-Bus API through `tuned-ppd`; `powerprofilesctl` is not needed
- Low-battery notifications at 20% and 10% (`hypr/battery-alert.sh`, started
  by `start-panel.sh`)
- Hyprland plugins via `hyprpm`, loaded at login by `hyprpm reload -n`:
  `hyprfocus` (from `hyprwm/hyprland-plugins`) and `Hyprspace`
  (`KZDKM/Hyprspace`, workspace overview on Super+Tab / Super+Shift+Tab).
  Install with `hyprpm add <repo-url>` and `hyprpm enable <name>`; run
  `hyprpm update` after every Hyprland update or they will not load
- JetBrains Mono, Noto Sans and Symbols Nerd Font Mono (Waybar and terminals)
- `breeze-gtk` and `breeze-icon-theme` -- the GTK/Qt widget theme is recoloured
  from the palette rather than replaced (see **Theming**)
- Optional: `hyprshutdown`
- Optional: Apidog AppImage at `~/.local/bin/Apidog.AppImage`

## Theming

`.config/theme/palette.toml` is the single source of truth for colour; nothing
else contains a raw hex value. `theme-apply` renders every themed component and
live-reloads what it can:

```sh
theme-apply              # render all configs and reload
theme-apply --dry-run    # show what would change
theme-apply --check      # verify colour contracts only
```

Each component is themed through its own native include mechanism, so the
hand-edited configs stay hand-editable and are never overwritten -- only the
small generated colour file each one pulls in:

| Component | Mechanism | Generated |
| --- | --- | --- |
| Hyprland | `require("theme")` | `hypr/theme.lua` |
| Hyprlock | `source =` | `hypr/theme-colors.conf` |
| Waybar / SwayNC | `@import url()` | `*/colors.css` |
| App launcher | `@import` / CSS vars | `hypr/launcher-colors.css` |
| Fuzzel | `include=` | `fuzzel/colors.ini` |
| WezTerm | `color_scheme =` | `wezterm/colors/palette.toml` |
| kitty | `include` | `kitty/current-theme.conf` |
| GTK 3/4 | `@import 'colors.css'` | `gtk-{3,4}.0/colors.css` |
| Qt / KDE | `[Colors:*]` blocks | `kdeglobals`, `color-schemes/*.colors` |
| Wallpaper | path file | `hypr/theme-wallpaper` |

A palette maps raw colours onto semantic names in three blocks -- `[roles]` for
UI surfaces, `[terminal]` for the sixteen ANSI slots, `[extra]` for cursor and
link colours. Renderers read only those mappings, never palette keys, so adding
a theme is a data change rather than a code change. `theme-apply` refuses to run
if a mapping points at a colour that does not exist.

Saved palettes: `palette-hyprvalley-nature.toml` (current), `palette-hermarchy.toml`,
`palette-osaka-jade.toml`, `palette-solitude.toml`, `palette-aetheria.toml`, `palette-akane.toml`,
`palette-kanagawa.toml`, `palette-catppuccin-mocha.toml`. Switch with Super+Shift+T, or:

```sh
cp ~/.config/theme/palette-<name>.toml ~/.config/theme/palette.toml && theme-apply
```

Two details worth knowing. **GTK is Breeze-shaped but palette-coloured**: the
Breeze GTK theme references ~86 `@*_breeze` variables it never defines (upstream
they come from `colorreload-gtk-module` reading the KDE scheme), so we generate
them instead -- which is why GTK follows the palette with no Catppuccin or Osaka
Jade GTK package installed. Run `theme-apply --check` after a `breeze-gtk` update.
**Qt reads `kdeglobals`, not the `.colors` file**: `ColorScheme=` is only a
label, so applying a scheme means merging its `[Colors:*]` blocks into
`kdeglobals`, which `theme-apply` does.

Generated files are committed so a fresh clone works before `theme-apply` has
been run -- `hyprland.lua` calls `require("theme")` and Hyprland will not start
without `hypr/theme.lua`.

## Hardware settings

Appearance is driven entirely by `.config/theme/palette.toml` (see **Theming**
below). The current palette is **HyprValley Nature**, inspired by
[HyprValley](https://github.com/AdiKsOnDev/HyprValley) (`Templates/Nature`):
deep pine-void (`#001011`), valley teal (`#104C51`), sunlit cream (`#EEF2C8`/`#FEFEB1`),
and Firewatch emerald-lime accents (`#3E9E8E` → `#C6E78E`). **Hermarchy**, **Osaka Jade**,
and other saved palettes remain one Super+Shift+T away. Waybar uses a slim floating-pill
layout (24px height + 4px top margin, matching the previous 28px footprint) with circular
dark-pine workspaces and grouped teal pills, keeping all 17 buttons intact.
Keyboard layouts, shortcuts, monitor assignments and existing panel actions are preserved.

The wallpaper `.config/hypr/wallpapers/material-you.jpg` comes from
[HyprYou](https://github.com/koeqaife/hyprland-material-you), whose license is
saved in `THIRD_PARTY/HyprYou-LICENSE`. The original Orbital wallpaper is retained.
`.config/hypr/wallpapers/osaka-jade-glowing-city.jpg` is upstream Osaka Jade's
"Glowing City" background, converted from `.webp` because this system's
`gdk-pixbuf` has no WebP loader; its MIT notice is in
`THIRD_PARTY/OsakaJade-LICENSE`.
The three `hermarchy-*.png` wallpapers are upstream Hermarchy's backgrounds; its
MIT notice is in `THIRD_PARTY/Hermarchy-LICENSE`.
The four `hyprvalley-nature-*` wallpapers come from
[HyprValley](https://github.com/AdiKsOnDev/HyprValley) (`Templates/Nature/Wallpapers`).
`swaybg` displays the wallpaper at login (system executable or `~/.local/bin/swaybg`).

Hyprland starts the panel script automatically at login. The script keeps one
Waybar supervisor running for the Wayland session and restarts Waybar after an
unexpected exit, with a two-second delay between attempts. Logs are written to
`~/.local/state/hypr-panel/waybar.log` (or under `$XDG_STATE_HOME`).

The configuration currently uses `HDMI-A-1` for workspaces 1–5 and `eDP-1`
for workspaces 6–10. Monitor resolutions, refresh rates, positions, and scales
are set in `.config/hypr/hyprland.lua`.

Waybar uses battery `BAT0` and laptop backlight `amdgpu_bl1`.

Brightness goes through `.config/hypr/brightness.sh`, which covers both kinds of
display: the internal panel via `brightnessctl`, and any external monitor that
answers DDC/CI via `ddcutil` -- `brightnessctl` cannot reach the latter at all.
Monitors are addressed by connector name, and the I2C bus map is cached in
`$XDG_RUNTIME_DIR`, re-probed when an unknown connector appears. Every step
clamps at 5%, so a screen never goes fully dark.

    brightness.sh up|down [step]           # focused monitor, step defaults to 5
    brightness.sh all up|down|set [arg]    # every display together
    brightness.sh on <connector> up|...    # one named output
    brightness.sh get [connector]          # percent, for Waybar
    brightness.sh rescan                   # re-probe DDC after a hotplug

The `XF86MonBrightness` keys adjust the focused monitor. **Super+Alt+Up/Down**
does the same from the main keyboard, for laptops whose Fn keys never emit those
events; adding **Shift** moves every display at once. Each change raises a
SwayNC popup with a progress bar and signals Waybar (`RTMIN+9`) to refresh.

Adjust the connector names for another machine.

## Restore

Install the required programs, back up the corresponding existing files under
`~/.config/`, then copy the contents of this repository's `.config/` there.
Review the monitor, battery, and backlight settings before reloading Hyprland
and Waybar. This configuration uses Hyprland's Lua API.

Run `systemctl --user daemon-reload` after restoring the systemd user target.
Hyprland runs `hypr/start-portals.sh` at login to export its display environment,
start `hyprland-session.target` (which activates `graphical-session.target`),
and start the desktop portal. It stops the session target at shutdown.
This Fedora installation does not ship a built-in `hyprland-session.target`;
the saved user target supplies it. File dialogs are routed to the KDE portal by
`.config/xdg-desktop-portal/hyprland-portals.conf`, which gives the Dolphin-style
chooser with a shared Places sidebar; screencopy stays with the Hyprland portal
and `org.freedesktop.impl.portal.Settings` stays with GTK so apps still read
"prefer dark". Sandboxed apps such as Telegram can still select real
home-directory files.
To apply this to an existing session, run `sh ~/.config/hypr/start-portals.sh`
after `daemon-reload`, then fully quit and reopen Telegram.
If a future Hyprland package supplies automatic systemd session management,
remove this custom target and the startup/shutdown hooks in favor of it.

The WezTerm launcher override in `.local/share/applications/` replaces the
packaged entry's `wezterm start` with `.config/hypr/terminal.sh`, so terminals
opened from fuzzel also keep their shells in the WezTerm mux server and survive
the lock screen (the packaged entry bypasses the mux, and those shells died with
the GUI). Update its absolute Exec path when restoring for a different user.
`.config/hypr/wezterm-reattach.sh` reopens the windows after unlock and logs to
`~/.local/state/hypr-panel/reattach.log`.

The Apidog launcher is saved separately under `.local/share/applications/`.
When restoring it for a different user, update its absolute Exec and Icon paths.
Its helper, `.config/hypr/launch-apidog.sh`, runs Apidog and its GTK file chooser
on native Wayland so they avoid XWayland blur when moving between the 100%
external display and the 150% laptop display. Quit and reopen Apidog from the
launcher after installing this change; existing processes retain their backend.
Apidog modal dialogs (including its file picker) float, center, and use 80% of
the monitor width and 75% of its height. When the AOC (`HDMI-A-1`) is connected
at config load, they open there. Otherwise they fit the selected display.

JetBrains Toolbox floats and opens centered on its monitor. Its main window
ignores X11 configure requests so tray placement cannot move it off-screen
with the external display to the left of the scaled laptop display.

## Connections

Click the network icon on either bar or press **Super+Shift+N** to open the
Orbital connection manager (`hypr/connections.py`). Right-click the bar icon
or choose Advanced for the NetworkManager connection editor.

The manager shows nearby Wi-Fi with band, signal strength and weak-signal
warnings, plus saved Wi-Fi, Ethernet and VPN connections.
Active connections appear first under Current connections, with a Settings button.
There is no periodic refresh timer. Use Refresh for a new scan; connection and
scan-completion events update the display. Automatic connection settings remain
controlled by NetworkManager.
Connect, disconnect, toggle Wi-Fi, and use the switch beside a saved connection to change automatic
connection. Its menu provides settings, password entry and a confirmed Forget
action. Passwords are passed to NetworkManager through standard input, never
saved in these dotfiles. Existing profiles and credentials stay in NetworkManager.

## Panel and notifications

The notification button (or Super+N) opens the themed SwayNotificationCenter:
quick access to connections, Bluetooth, lock and power; volume with optional
per-app controls; laptop brightness; and media artwork when a player is active.
Its configuration and CSS are mirrored under `.config/swaync/`.
The stylesheet extends `/etc/xdg/swaync/style.css` (SwayNC 0.12.6).

Both bars are now identical -- same height (28), same modules -- so the laptop no
longer runs a reduced set. Volume shows as `{icon} {volume}%`: scroll to adjust
in 5% steps, click to mute, right-click for sound settings. Brightness sits
beside it on both bars, each bar reading the display it belongs to: the laptop
bar the `amdgpu_bl1` backlight, the desktop bar the AOC over DDC/CI. Scroll up
or left-click to brighten, scroll down or right-click to dim.
MPRIS is an icon-only transport button: it shows a pause
glyph while playing, a play glyph when paused, and hides itself when no player is
running. Click toggles, right-click skips, scroll moves between tracks.
The application button and `Super+Space` toggle the two-pane app launcher
(`hypr/app-launcher.sh`); `Super+1..0` and `Super+Shift+1..0` also bind the
numpad keys (`code:79`–`90`) regardless of NumLock or Shift state.
Restore `.config/swaync/` alongside the other configs and reload SwayNC with
`swaync-client -R` and `swaync-client -rs`.

## Lock, idle and sleep

**Super+L** runs `hypr/lock.sh`, which locks the session and then blanks the
displays. Any input wakes them.

Blanking (`hypr/screen-blank.sh`) sets internal panels to backlight 0 via
`brightnessctl` and external monitors to brightness 0 over DDC (`ddcutil`)
instead of using DPMS-off. Putting the AOC into DPMS standby made it drop HDMI
hotplug (killing WezTerm and causing hypridle wake loops), and DPMS-off on the
AMD HawkPoint DCN 3.1.4 GPU triggered long modesets, CRTC flip timeouts, and
unrecoverable SMU/`gfxoff` hangs. Real power savings come from `hypridle`'s
auto-suspend timeout.

The script goes through `loginctl lock-session` rather than calling `hyprlock`
directly, so the lock, the sleep hook and any idle timeout all run the same
code path. `hypridle` provides that path and must be running:

```sh
systemctl --user enable --now hypridle.service
```

Its unit ships with the `hypridle` package and is bound to
`graphical-session.target`, which `hyprland-session.target` activates.

`hypr/hypridle.conf` sets `before_sleep_cmd = loginctl lock-session`, so the
machine locks *before* suspending and never resumes onto an unlocked desktop --
this is what was missing when sleep did not appear to shut the UI down.
hypridle holds a sleep inhibitor until it observes the Wayland session lock
(via `ext-session-lock`, not `LockedHint`, which hyprlock does not set), then
releases it so suspend proceeds. `after_sleep_cmd` runs
`hypr/screen-blank.sh on force` to restore DPMS and backlight after resume.

Active idle timeouts in `hypr/hypridle.conf`:

- **15s** (while `hyprlock` is running): dim displays to backlight 0
- **5m**: auto-lock and dim displays
- **10m**: suspend (`systemctl suspend`)

### AMD HawkPoint GPU stability

On the Acer Aspire A15-41M (AMD HawkPoint / DCN 3.1.4 integrated GPU), two
system-level settings sit outside `~/.config` alongside the compositor
mitigations tracked here (`direct_scanout = 0` in `hypr/hyprland.lua` and
backlight-0 blanking in `hypr/screen-blank.sh`):

1. **Kernel parameters (disable PSR and `gfxoff`):** `SMU: No response` /
   `Failed to disable gfxoff!` hangs leave both the GPU and ACPI `ALIB` wedged.
   On Fedora, apply both flags across all kernels and reboot:

   ```sh
   sudo grubby --update-kernel=ALL --args="amdgpu.dcdebugmask=0x10 amdgpu.ppfeaturemask=0xfff73fff"
   ```

   (`0xfff73fff` clears only `PP_GFXOFF_MASK` (`0x8000`) from this GPU's default
   `0xfff7bfff` mask. To revert: `sudo grubby --update-kernel=ALL --remove-args="amdgpu.ppfeaturemask"`.)

2. **Mattermost hardware acceleration:** Set `"enableHardwareAcceleration": false`
   in `~/.var/app/com.mattermost.Desktop/config/Mattermost/config.json` (its
   Electron GPU process was the most frequent trigger for `ring gfx_0.0.0 timeout`
   hangs).

3. **BIOS updates:** Keep the laptop BIOS up to date, as AMD SMU firmware and
   ACPI `ALIB` methods ship inside the BIOS rather than `linux-firmware`.

### Terminals survive the lock screen

Blanking puts the external AOC monitor to sleep, and it then drops off the bus
(`Connector HDMI-A-1 disconnected`). For a moment the WezTerm window sits on no
screen, and WezTerm's X11 frontend quits ("window is not in any screen;
terminating"). Every tab used to go with it.

The shells now live in `wezterm-mux-server` (`unix_domains` plus
`default_gui_startup_args = { "connect", "unix" }` in `wezterm/wezterm.lua`),
so a GUI crash only closes the window:

- **Super+Return** runs `hypr/terminal.sh`. With a GUI already open it asks
  that GUI for a new window (`wezterm cli spawn --new-window --domain-name unix`).
  Without one, it runs `wezterm connect unix`, which brings back every shell
  still alive in the mux.
- `hypridle.conf`'s `lock_cmd` runs `hypr/wezterm-reattach.sh` once hyprlock
  exits. If the GUI died while locked and the mux still has panes, the script
  reopens them on its own.

Note the dispatcher syntax. This configuration uses Hyprland's Lua API, where
`hyprctl dispatch dpms off` is parsed as Lua and fails. The working form is:

```sh
hyprctl dispatch 'hl.dsp.dpms("off")'
```

`hl.dsp.dpms("off")` on its own only *builds* a dispatcher object; `hyprctl
dispatch` is what wraps it in `hl.dispatch(...)` and executes it.

## CPU temperature

Both panels display AMD CPU Tctl temperature using Waybar's temperature module,
refreshed every five seconds. Amber starts at 80°C and red at 95°C; these are
display thresholds. The sensor is resolved under `/sys/devices/pci0000:00/0000:00:18.3/hwmon`
with `temp1_input`, so hwmon numbering changes do not affect it.
On different hardware, update `hwmon-path-abs` and `input-filename` in both bars.

## Notification popups

SwayNC's default popup timeout is 30 seconds for normal, low and critical
notifications. Expired popups remain in the notification center (Super+N).
Hovering pauses the popup timer; leaving starts it again. Applications that
explicitly request a positive expiration time override SwayNC's defaults.

## Laptop layout

The laptop uses a 1600×900 logical desktop at 120% scale. The flat bar fits the
full module set at that width, which the previous rounded capsules could not --
removing the pill padding recovered roughly 40% of the horizontal space. The
external display runs the same bar at 100% scale.

The wallpaper is named by `theme/palette.toml` and resolved into
`hypr/theme-wallpaper`, which both `start-wallpaper.sh` and Hyprlock's
`$wallpaper` read -- so desktop and lock screen always agree. The original vector
wallpaper `hypr/wallpapers/lavender-dunes.svg` is retained as the fallback used
when a palette declares none. The wallpaper is run by the systemd user
unit `hypr-wallpaper.service`, started by `hypr/start-panel.sh`, and stopped
with the Hyprland session. After restoring run `systemctl --user daemon-reload`
and `systemctl --user start hypr-wallpaper.service` inside Hyprland.
The helper accepts system swaybg or `~/.local/bin/swaybg`.
