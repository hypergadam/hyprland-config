#!/usr/bin/env python3
"""HyprValley-inspired two-pane GTK4 + Layer Shell application launcher.

Runs as a lightweight resident daemon toggled via SIGUSR1 (`app-launcher.sh`)
so Super+Space opens nearly instantaneously (<30ms) while staying synced with
`theme-apply` colors (`launcher-colors.css`) and wallpaper (`theme-wallpaper`).
"""
from __future__ import annotations

import argparse
import ctypes
import hashlib
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

# Must be loaded before Gtk/Gdk initialize Wayland.
ctypes.CDLL("libgtk4-layer-shell.so.0")

import gi  # noqa: E402

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("GdkPixbuf", "2.0")
gi.require_version("Gtk4LayerShell", "1.0")
try:
    gi.require_version("GioUnix", "2.0")
    from gi.repository import GioUnix  # noqa: E402

    DesktopAppInfo = GioUnix.DesktopAppInfo
except Exception:
    from gi.repository import Gio as _Gio  # noqa: E402

    DesktopAppInfo = _Gio.DesktopAppInfo

from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk, Gtk4LayerShell, Pango  # noqa: E402

CONFIG_DIR = Path.home() / ".config" / "hypr"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))

PID_FILE = RUNTIME_DIR / "hypr-app-launcher.pid"
COLORS_CSS = CONFIG_DIR / "launcher-colors.css"
WALLPAPER_CONF = CONFIG_DIR / "theme-wallpaper"
FALLBACK_WALLPAPER = CONFIG_DIR / "wallpapers" / "hyprvalley-nature-green-sunset.jpg"
FRECENCY_FILE = CACHE_DIR / "hypr-launcher-frecency.json"

WINDOW_WIDTH = 780
WINDOW_HEIGHT = 460
PANE_WIDTH = WINDOW_WIDTH // 2

STATIC_CSS = """
window.launcher-window {
    background: transparent;
}

.launcher-frame {
    background-color: @launcher_bg;
    border: 2px solid @launcher_border;
    border-radius: 16px;
}

.left-pane {
    background-color: @bg_deep;
    border-top-left-radius: 14px;
    border-bottom-left-radius: 14px;
}

.wallpaper-pic {
    border-top-left-radius: 14px;
    border-bottom-left-radius: 14px;
}

.search-box {
    background-color: @launcher_search_bg;
    border: 1px solid @launcher_search_border;
    border-radius: 12px;
    padding: 4px 14px;
    min-height: 36px;
}

.search-box:focus-within {
    border-color: @accent;
}

.search-icon {
    color: @fg_muted;
}

entry.search-entry,
entry.search-entry:focus-within {
    background: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    outline: none;
    color: @fg;
    caret-color: @accent_dim;
    font-family: "JetBrains Mono", "Noto Sans", sans-serif;
    font-size: 13.5px;
    font-weight: 500;
    min-height: 28px;
    padding: 0;
}

entry.search-entry > text > placeholder {
    color: @fg_disabled;
}

.right-pane {
    background-color: @launcher_list_bg;
    border-top-right-radius: 14px;
    border-bottom-right-radius: 14px;
    padding: 14px 12px;
}

scrolledwindow.app-scroll {
    background: transparent;
}

scrolledwindow.app-scroll scrollbar {
    opacity: 0;
}

scrolledwindow.app-scroll scrollbar slider {
    min-width: 4px;
    min-height: 4px;
    margin: 0;
}

listbox.app-list {
    background: transparent;
}

listbox.app-list > row.app-row {
    background: transparent;
    background-image: none;
    border-radius: 10px;
    padding: 8px 14px;
    margin: 2px 0;
    transition: background-color 120ms ease;
}

listbox.app-list > row.app-row:hover {
    background-color: @launcher_hover;
    background-image: none;
}

listbox.app-list > row.app-row:selected,
listbox.app-list > row.app-row:selected:focus,
listbox.app-list > row.app-row:selected:hover {
    background-color: @launcher_selected;
    background-image: none;
}

.app-name {
    color: @fg;
    font-family: "JetBrains Mono", "Noto Sans", sans-serif;
    font-size: 13px;
    font-weight: 500;
}

listbox.app-list > row.app-row:selected .app-name {
    color: @launcher_selected_fg;
    font-weight: 700;
}

.empty-label {
    color: @fg_muted;
    font-family: "JetBrains Mono", "Noto Sans", sans-serif;
    font-size: 13px;
}
"""

FALLBACK_COLORS = """
@define-color bg #081A1D;
@define-color bg_deep #001011;
@define-color bg_selected #104C51;
@define-color fg #EEF2C8;
@define-color fg_muted #8FB8A8;
@define-color fg_disabled #527A72;
@define-color accent #3E9E8E;
@define-color accent_dim #C6E78E;
@define-color outline #1E6B70;
@define-color launcher_bg rgba(0, 16, 17, 0.96);
@define-color launcher_list_bg rgba(0, 16, 17, 0.96);
@define-color launcher_border rgba(62, 158, 142, 0.65);
@define-color launcher_search_bg rgba(0, 16, 17, 0.94);
@define-color launcher_search_border rgba(30, 107, 112, 0.70);
@define-color launcher_hover rgba(16, 76, 81, 0.45);
@define-color launcher_selected #104C51;
@define-color launcher_selected_fg #EEF2C8;
"""


def read_wallpaper_path() -> Path | None:
    if WALLPAPER_CONF.is_file():
        for line in WALLPAPER_CONF.read_text(encoding="utf-8", errors="ignore").splitlines():
            s = line.strip()
            if s and not s.startswith("#"):
                p = Path(s).expanduser()
                if p.is_file():
                    return p
    if FALLBACK_WALLPAPER.is_file():
        return FALLBACK_WALLPAPER
    return None


def get_cached_wallpaper_file(src: Path) -> Path:
    """Center-crop and scale the theme wallpaper to exact left-pane dimensions."""
    try:
        st = src.stat()
        key = hashlib.sha256(
            f"{src}:{st.st_mtime_ns}:{st.st_size}:{PANE_WIDTH}x{WINDOW_HEIGHT}".encode()
        ).hexdigest()[:16]
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        cached = CACHE_DIR / f"hypr-launcher-wall-{key}.jpg"
        if cached.is_file():
            return cached
        for old in CACHE_DIR.glob("hypr-launcher-wall-*.jpg"):
            old.unlink(missing_ok=True)

        pb = GdkPixbuf.Pixbuf.new_from_file(str(src))
        src_w, src_h = pb.get_width(), pb.get_height()
        target_ratio = PANE_WIDTH / WINDOW_HEIGHT
        src_ratio = src_w / src_h

        if src_ratio > target_ratio:
            crop_h = src_h
            crop_w = max(1, int(round(src_h * target_ratio)))
            off_x = max(0, (src_w - crop_w) // 2)
            off_y = 0
        else:
            crop_w = src_w
            crop_h = max(1, int(round(src_w / target_ratio)))
            off_x = 0
            off_y = max(0, (src_h - crop_h) // 2)

        cropped = pb.new_subpixbuf(off_x, off_y, crop_w, crop_h)
        scaled = cropped.scale_simple(
            PANE_WIDTH, WINDOW_HEIGHT, GdkPixbuf.InterpType.BILINEAR
        )
        scaled.savev(str(cached), "jpeg", ["quality"], ["92"])
        return cached
    except Exception:
        return src


def load_frecency() -> dict[str, dict[str, float]]:
    try:
        if FRECENCY_FILE.is_file():
            data = json.loads(FRECENCY_FILE.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {}


def record_launch(app_id: str) -> None:
    if not app_id:
        return
    try:
        data = load_frecency()
        entry = data.get(app_id, {"count": 0, "last": 0.0})
        entry["count"] = int(entry.get("count", 0)) + 1
        entry["last"] = time.time()
        data[app_id] = entry
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        FRECENCY_FILE.write_text(json.dumps(data), encoding="utf-8")
    except Exception:
        pass


def frecency_score(entry: dict[str, float] | None, now: float) -> float:
    if not entry:
        return 0.0
    count = float(entry.get("count", 0))
    age_days = max(0.0, (now - float(entry.get("last", 0))) / 86400.0)
    return count / (1.0 + age_days * 0.25)


class AppEntry:
    __slots__ = ("info", "app_id", "name", "name_l", "words", "haystack", "frecency", "row")

    def __init__(self, info: Gio.AppInfo, frecency: float) -> None:
        self.info = info
        self.app_id = info.get_id() or info.get_name() or ""
        self.name = info.get_display_name() or info.get_name() or "Application"
        self.name_l = self.name.lower()
        self.words = [w for w in self.name_l.replace("-", " ").replace("_", " ").split() if w]

        parts = [self.name_l]
        for getter in (info.get_generic_name, info.get_description, info.get_executable):
            try:
                val = getter()
                if val:
                    parts.append(val.lower())
            except Exception:
                pass
        if isinstance(info, DesktopAppInfo):
            try:
                kw = info.get_keywords()
                if kw:
                    parts.extend(k.lower() for k in kw if k)
            except Exception:
                pass
        self.haystack = "\n".join(parts)
        self.frecency = frecency
        self.row: Gtk.ListBoxRow | None = None

    def match_rank(self, q: str) -> int | None:
        if not q:
            return 0
        if self.name_l.startswith(q):
            return 0
        if any(w.startswith(q) for w in self.words):
            return 1
        if q in self.name_l:
            return 2
        if q in self.haystack:
            return 3
        return None


class AppLauncher(Gtk.Application):
    def __init__(self, show_on_start: bool = True) -> None:
        super().__init__(
            application_id="local.hypr.AppLauncher",
            flags=Gio.ApplicationFlags.NON_UNIQUE,
        )
        self.show_on_start = show_on_start
        self.initialized = False
        self.win: Gtk.Window | None = None
        self.pic: Gtk.Picture | None = None
        self.entry: Gtk.Entry | None = None
        self.list_box: Gtk.ListBox | None = None
        self.scrolled: Gtk.ScrolledWindow | None = None
        self.stack: Gtk.Stack | None = None
        self.css_provider: Gtk.CssProvider | None = None
        self.colors_mtime: int = -1
        self.wall_mtime: int = -1
        self.apps_loaded_at: float = 0.0
        self._last_apps_mtimes: tuple[int, ...] | None = None
        self.query = ""
        self.entries: list[AppEntry] = []
        self.row_to_entry: dict[Gtk.ListBoxRow, AppEntry] = {}
        self.visible_rows: list[Gtk.ListBoxRow] = []
        self.rank_cache: dict[Gtk.ListBoxRow, int | None] = {}

    def do_activate(self) -> None:
        if not self.initialized:
            self.initialized = True
            self.hold()
            self._load_css()
            self._build_window()
            self._setup_signal_pipe()
            self._populate_apps()
            if self.show_on_start:
                self._show_launcher()
        else:
            self._toggle_launcher()

    def _setup_signal_pipe(self) -> None:
        r_fd, w_fd = os.pipe()
        os.set_blocking(r_fd, False)
        os.set_blocking(w_fd, False)
        signal.set_wakeup_fd(w_fd, warn_on_full_buffer=False)
        signal.signal(signal.SIGUSR1, lambda *_: None)
        signal.signal(signal.SIGTERM, lambda *_: None)
        signal.signal(signal.SIGINT, lambda *_: None)

        def on_wake(_source, _cond) -> bool:
            try:
                data = os.read(r_fd, 64)
            except BlockingIOError:
                return True
            for sig in data:
                if sig == signal.SIGUSR1:
                    self._toggle_launcher()
                elif sig in (signal.SIGTERM, signal.SIGINT):
                    self.quit()
                    return False
            return True

        GLib.io_add_watch(
            GLib.IOChannel.unix_new(r_fd),
            GLib.PRIORITY_DEFAULT,
            GLib.IOCondition.IN,
            on_wake,
        )

    def _toggle_launcher(self) -> None:
        if self.win is None:
            return
        if self.win.is_visible():
            self._hide_launcher()
        else:
            self._show_launcher()

    def _apps_dirs_mtime(self) -> tuple[int, ...]:
        dirs = (
            Path("/usr/share/applications"),
            Path.home() / ".local/share/applications",
            Path("/var/lib/flatpak/exports/share/applications"),
            Path.home() / ".local/share/flatpak/exports/share/applications",
        )
        mtimes = []
        for d in dirs:
            try:
                mtimes.append(d.stat().st_mtime_ns)
            except Exception:
                mtimes.append(-1)
        return tuple(mtimes)

    def _show_launcher(self) -> None:
        if self.win is None:
            return
        self._refresh_theme_if_changed()
        mtimes = self._apps_dirs_mtime()
        if mtimes != getattr(self, "_last_apps_mtimes", None):
            self._last_apps_mtimes = mtimes
            self._populate_apps()
        else:
            self._refresh_frecency()
        if self.entry.get_text():
            self.entry.set_text("")
        else:
            self.query = ""
            self._apply_filter_and_select()
        self.win.present()
        self.entry.grab_focus()

    def _hide_launcher(self) -> None:
        if self.win is not None:
            self.win.set_visible(False)

    def _load_css(self) -> None:
        display = Gdk.Display.get_default()
        self.css_provider = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_display(
            display, self.css_provider, Gtk.STYLE_PROVIDER_PRIORITY_USER
        )
        self._reload_css_data()

    def _reload_css_data(self) -> None:
        if COLORS_CSS.is_file():
            self.colors_mtime = COLORS_CSS.stat().st_mtime_ns
            color_css = COLORS_CSS.read_text(encoding="utf-8")
        else:
            self.colors_mtime = -1
            color_css = FALLBACK_COLORS
        self.css_provider.load_from_data((color_css + "\n" + STATIC_CSS).encode("utf-8"))

    def _reload_wallpaper(self) -> None:
        if WALLPAPER_CONF.is_file():
            self.wall_mtime = WALLPAPER_CONF.stat().st_mtime_ns
        else:
            self.wall_mtime = -1
        wall = read_wallpaper_path()
        if wall is not None and self.pic is not None:
            self.pic.set_filename(str(get_cached_wallpaper_file(wall)))

    def _refresh_theme_if_changed(self) -> None:
        try:
            cm = COLORS_CSS.stat().st_mtime_ns if COLORS_CSS.is_file() else -1
            if cm != self.colors_mtime:
                self._reload_css_data()
        except Exception:
            pass
        try:
            wm = WALLPAPER_CONF.stat().st_mtime_ns if WALLPAPER_CONF.is_file() else -1
            if wm != self.wall_mtime:
                self._reload_wallpaper()
        except Exception:
            pass

    def _build_window(self) -> None:
        win = Gtk.Window(application=self)
        win.add_css_class("launcher-window")
        win.set_default_size(WINDOW_WIDTH, WINDOW_HEIGHT)
        win.set_resizable(False)
        win.set_decorated(False)
        win.connect("close-request", lambda *_: (self._hide_launcher(), True)[-1])

        Gtk4LayerShell.init_for_window(win)
        Gtk4LayerShell.set_namespace(win, "hypr-app-launcher")
        Gtk4LayerShell.set_layer(win, Gtk4LayerShell.Layer.OVERLAY)
        Gtk4LayerShell.set_keyboard_mode(win, Gtk4LayerShell.KeyboardMode.EXCLUSIVE)

        frame = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        frame.add_css_class("launcher-frame")
        frame.set_homogeneous(True)
        frame.set_overflow(Gtk.Overflow.HIDDEN)
        frame.set_size_request(WINDOW_WIDTH, WINDOW_HEIGHT)

        # Left pane: theme wallpaper + floating search box
        left_overlay = Gtk.Overlay()
        left_overlay.add_css_class("left-pane")
        left_overlay.set_overflow(Gtk.Overflow.HIDDEN)
        left_overlay.set_size_request(PANE_WIDTH, WINDOW_HEIGHT)

        pic = Gtk.Picture()
        pic.add_css_class("wallpaper-pic")
        pic.set_content_fit(Gtk.ContentFit.COVER)
        pic.set_can_shrink(True)
        pic.set_hexpand(True)
        pic.set_vexpand(True)
        self.pic = pic
        self._reload_wallpaper()
        left_overlay.set_child(pic)

        search_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        search_box.add_css_class("search-box")
        search_box.set_valign(Gtk.Align.START)
        search_box.set_halign(Gtk.Align.FILL)
        search_box.set_margin_top(18)
        search_box.set_margin_start(18)
        search_box.set_margin_end(18)

        search_icon = Gtk.Image.new_from_icon_name("system-search-symbolic")
        search_icon.add_css_class("search-icon")
        search_icon.set_pixel_size(16)
        search_box.append(search_icon)

        entry = Gtk.Entry()
        entry.add_css_class("search-entry")
        entry.set_has_frame(False)
        entry.set_hexpand(True)
        entry.set_placeholder_text("Search applications…")
        entry.connect("changed", self._on_search_changed)
        entry.connect("activate", lambda *_: self._launch_selected())
        search_box.append(entry)

        left_overlay.add_overlay(search_box)
        frame.append(left_overlay)

        # Right pane: scrollable application list
        right_pane = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        right_pane.add_css_class("right-pane")
        right_pane.set_size_request(PANE_WIDTH, WINDOW_HEIGHT)
        right_pane.set_hexpand(True)
        right_pane.set_vexpand(True)

        list_box = Gtk.ListBox()
        list_box.add_css_class("app-list")
        list_box.set_selection_mode(Gtk.SelectionMode.SINGLE)
        list_box.set_activate_on_single_click(True)
        list_box.set_can_focus(False)
        list_box.connect("row-activated", self._on_row_activated)

        scrolled = Gtk.ScrolledWindow()
        scrolled.add_css_class("app-scroll")
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.EXTERNAL)
        scrolled.set_can_focus(False)
        scrolled.set_vexpand(True)
        scrolled.set_hexpand(True)
        scrolled.set_child(list_box)

        empty_label = Gtk.Label(label="No matching applications")
        empty_label.add_css_class("empty-label")
        empty_label.set_valign(Gtk.Align.CENTER)
        empty_label.set_halign(Gtk.Align.CENTER)

        stack = Gtk.Stack()
        stack.set_can_focus(False)
        stack.set_vexpand(True)
        stack.set_hexpand(True)
        stack.add_named(scrolled, "list")
        stack.add_named(empty_label, "empty")
        stack.set_visible_child_name("list")

        right_pane.append(stack)
        frame.append(right_pane)

        key_ctrl = Gtk.EventControllerKey()
        key_ctrl.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        key_ctrl.connect("key-pressed", self._on_key_pressed)
        win.add_controller(key_ctrl)

        win.set_child(frame)
        self.win = win
        self.entry = entry
        self.list_box = list_box
        self.scrolled = scrolled
        self.stack = stack

    def _populate_apps(self) -> None:
        self.list_box.set_filter_func(None)
        self.list_box.set_sort_func(None)
        while True:
            first = self.list_box.get_row_at_index(0)
            if first is None:
                break
            self.list_box.remove(first)
        self.row_to_entry.clear()

        now = time.time()
        frec = load_frecency()
        seen_names: set[str] = set()
        entries: list[AppEntry] = []

        for info in Gio.AppInfo.get_all():
            if not info.should_show():
                continue
            name = info.get_display_name() or info.get_name() or ""
            if not name:
                continue
            app_id = info.get_id() or name
            dedupe_key = (app_id.lower(), name.lower())
            if dedupe_key in seen_names:
                continue
            seen_names.add(dedupe_key)
            entries.append(AppEntry(info, frecency_score(frec.get(app_id), now)))

        entries.sort(key=lambda e: (-e.frecency, e.name_l))
        self.entries = entries
        self.apps_loaded_at = time.monotonic()
        self._last_apps_mtimes = self._apps_dirs_mtime()

        for item in entries:
            row = Gtk.ListBoxRow()
            row.add_css_class("app-row")
            row.set_can_focus(False)

            box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
            box.set_valign(Gtk.Align.CENTER)

            gicon = item.info.get_icon()
            if isinstance(gicon, Gio.FileIcon):
                fpath = gicon.get_file().get_path()
                if (
                    not fpath
                    or not os.path.isfile(fpath)
                    or GdkPixbuf.Pixbuf.get_file_info(fpath)[0] is None
                ):
                    gicon = None
            if gicon is not None:
                img = Gtk.Image.new_from_gicon(gicon)
            else:
                img = Gtk.Image.new_from_icon_name("application-x-executable")
            img.set_pixel_size(26)
            box.append(img)

            lbl = Gtk.Label(label=item.name, xalign=0)
            lbl.add_css_class("app-name")
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            lbl.set_hexpand(True)
            box.append(lbl)

            row.set_child(box)
            item.row = row
            self.row_to_entry[row] = item
            self.list_box.append(row)

        self.list_box.set_filter_func(self._filter_row)
        self.list_box.set_sort_func(self._sort_rows)
        self._apply_filter_and_select()

    def _refresh_frecency(self) -> None:
        now = time.time()
        frec = load_frecency()
        for item in self.entries:
            item.frecency = frecency_score(frec.get(item.app_id), now)

    def _filter_row(self, row: Gtk.ListBoxRow) -> bool:
        return self.rank_cache.get(row) is not None

    def _sort_rows(self, row_a: Gtk.ListBoxRow, row_b: Gtk.ListBoxRow) -> int:
        ra = self.rank_cache.get(row_a)
        rb = self.rank_cache.get(row_b)
        if ra is None and rb is None:
            return 0
        if ra is None:
            return 1
        if rb is None:
            return -1
        if ra != rb:
            return -1 if ra < rb else 1
        ea = self.row_to_entry[row_a]
        eb = self.row_to_entry[row_b]
        if ea.frecency != eb.frecency:
            return -1 if ea.frecency > eb.frecency else 1
        if ea.name_l != eb.name_l:
            return -1 if ea.name_l < eb.name_l else 1
        return 0

    def _apply_filter_and_select(self) -> None:
        q = self.query
        matched: list[tuple[int, float, str, Gtk.ListBoxRow]] = []
        self.rank_cache.clear()
        for item in self.entries:
            row = item.row
            if row is None:
                continue
            rank = item.match_rank(q)
            self.rank_cache[row] = rank
            if rank is not None:
                matched.append((rank, -item.frecency, item.name_l, row))

        matched.sort(key=lambda t: (t[0], t[1], t[2]))
        self.visible_rows = [t[3] for t in matched]

        self.list_box.invalidate_filter()
        self.list_box.invalidate_sort()

        if self.visible_rows:
            self.stack.set_visible_child_name("list")
            self.list_box.select_row(self.visible_rows[0])
            adj = self.scrolled.get_vadjustment()
            if adj is not None:
                adj.set_value(0)
        else:
            self.list_box.unselect_all()
            self.stack.set_visible_child_name("empty")

    def _on_search_changed(self, entry: Gtk.Entry) -> None:
        self.query = entry.get_text().strip().lower()
        self._apply_filter_and_select()

    def _move_selection(self, delta: int) -> None:
        if not self.visible_rows:
            return
        cur = self.list_box.get_selected_row()
        try:
            idx = self.visible_rows.index(cur) if cur is not None else -1
        except ValueError:
            idx = -1
        if idx < 0:
            new_idx = 0
        else:
            new_idx = max(0, min(len(self.visible_rows) - 1, idx + delta))
        target = self.visible_rows[new_idx]
        self.list_box.select_row(target)
        GLib.idle_add(self._scroll_to_row, target)

    def _scroll_to_row(self, row: Gtk.ListBoxRow) -> bool:
        if self.scrolled is None or self.list_box is None:
            return False
        adj = self.scrolled.get_vadjustment()
        if adj is None:
            return False
        ok, rect = row.compute_bounds(self.list_box)
        if not ok:
            return False
        top = rect.origin.y
        bottom = top + rect.size.height
        val = adj.get_value()
        page = adj.get_page_size()
        if top < val:
            adj.set_value(top)
        elif bottom > val + page:
            adj.set_value(bottom - page)
        return False

    def _on_key_pressed(self, _ctrl, keyval: int, _keycode: int, state: Gdk.ModifierType) -> bool:
        ctrl = bool(state & Gdk.ModifierType.CONTROL_MASK)
        if keyval == Gdk.KEY_Escape:
            self._hide_launcher()
            return True
        if keyval in (Gdk.KEY_Down, Gdk.KEY_KP_Down, Gdk.KEY_Tab) or (ctrl and keyval == Gdk.KEY_n):
            self._move_selection(1)
            return True
        if keyval in (Gdk.KEY_Up, Gdk.KEY_KP_Up, Gdk.KEY_ISO_Left_Tab) or (ctrl and keyval == Gdk.KEY_p):
            self._move_selection(-1)
            return True
        if keyval == Gdk.KEY_Page_Down:
            self._move_selection(6)
            return True
        if keyval == Gdk.KEY_Page_Up:
            self._move_selection(-6)
            return True
        if keyval in (Gdk.KEY_Return, Gdk.KEY_KP_Enter):
            self._launch_selected()
            return True
        return False

    def _on_row_activated(self, _lb: Gtk.ListBox, row: Gtk.ListBoxRow) -> None:
        entry = self.row_to_entry.get(row)
        if entry is not None:
            self._launch_entry(entry)

    def _launch_selected(self) -> None:
        row = self.list_box.get_selected_row()
        if row is not None and row.get_visible():
            entry = self.row_to_entry.get(row)
            if entry is not None:
                self._launch_entry(entry)

    def _launch_entry(self, item: AppEntry) -> None:
        self._hide_launcher()
        record_launch(item.app_id)
        desktop_file = item.info.get_filename() if isinstance(item.info, DesktopAppInfo) else None
        if desktop_file:
            subprocess.Popen(
                ["setsid", "-f", "gio", "launch", desktop_file],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        else:
            item.info.launch([], None)


def write_pid() -> None:
    try:
        PID_FILE.write_text(str(os.getpid()), encoding="utf-8")
    except Exception:
        pass


def clear_pid() -> None:
    try:
        if PID_FILE.is_file() and PID_FILE.read_text(encoding="utf-8").strip() == str(os.getpid()):
            PID_FILE.unlink(missing_ok=True)
    except Exception:
        pass


def main() -> int:
    signal.signal(signal.SIGUSR1, signal.SIG_IGN)
    parser = argparse.ArgumentParser()
    parser.add_argument("--daemon", action="store_true", help="Start hidden in background")
    args, remaining = parser.parse_known_args()

    write_pid()
    app = AppLauncher(show_on_start=not args.daemon)
    try:
        return app.run([sys.argv[0], *remaining])
    finally:
        clear_pid()


if __name__ == "__main__":
    raise SystemExit(main())
