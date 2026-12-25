#!/usr/bin/env python3
"""
Rowe Disc Ripper (v1.6 - Linux GUI Edition)
Native GTK4 / Libadwaita interface for the MakeMKV + HandBrakeCLI pipeline.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk

# ==========================================
# CONFIGURATION PATHS (Matches RipDiscLinux.sh)
# ==========================================
MOVIE_LIB = "/mnt/rowe/Movies and TV/Movies"
TV_LIB = "/mnt/rowe/Movies and TV/TV Shows"

TEMP_DIR_MAIN = os.path.join(os.path.expanduser("~"), "tmp")
TEMP_DIR_ALT = "/mnt/data/Temp"

VERSION = "v1.6"
APP_ID = "com.rowe.RipDisc"
SCRIPT_DIR = Path(__file__).resolve().parent
ICON_PATH = SCRIPT_DIR / "RipDisc.svg"

# ==========================================
# SUBTLE MONOCHROME + COLOR POP CSS
# ==========================================
APP_CSS = """
.rip-title {
    font-size: 1.25em;
    font-weight: 800;
    letter-spacing: 0.4px;
}
.rip-subtitle {
    font-size: 0.9em;
    opacity: 0.65;
}
.badge-pill {
    padding: 3px 10px;
    border-radius: 999px;
    font-size: 0.78em;
    font-weight: 700;
}
.badge-ready {
    background-color: alpha(#2ec27e, 0.18);
    color: #2ec27e;
}
.badge-waiting {
    background-color: alpha(#e5a50a, 0.18);
    color: #e5a50a;
}
.badge-error {
    background-color: alpha(#e01b24, 0.18);
    color: #e01b24;
}
.badge-neutral {
    background-color: alpha(currentColor, 0.10);
}
.badge-cyan {
    background-color: alpha(#3584e4, 0.18);
    color: #3584e4;
}
.mono-preview {
    font-family: monospace;
    font-size: 0.9em;
}
.log-view {
    font-family: monospace;
    font-size: 0.85em;
    padding: 8px;
}
.step-label {
    font-weight: 700;
    font-size: 1.02em;
}
.complete-card {
    border: 1px solid alpha(#2ec27e, 0.45);
    border-radius: 12px;
    padding: 14px 16px;
    background-color: alpha(#2ec27e, 0.08);
}
.error-card {
    border: 1px solid alpha(#e01b24, 0.45);
    border-radius: 12px;
    padding: 14px 16px;
    background-color: alpha(#e01b24, 0.08);
}
"""


# ==========================================
# SYSTEM HELPERS
# ==========================================
def find_makemkv() -> str | None:
    for cmd in ("makemkvcon", "makemkv.makemkvcon"):
        if shutil.which(cmd):
            return cmd
    return None


def find_handbrake() -> str | None:
    return shutil.which("HandBrakeCLI")


def get_free_space_str(path: str) -> str:
    check_path = path if os.path.isdir(path) else os.path.dirname(path)
    try:
        usage = shutil.disk_usage(check_path)
        gb = usage.free / (1024**3)
        if gb >= 1024:
            return f"{gb / 1024:.2f} TB free"
        return f"{gb:.1f} GB free"
    except OSError:
        return "n/a"


def get_optical_status() -> tuple[str, str, str]:
    """Return (state, badge_text, detail_text). state in {'ready', 'waiting', 'missing'}."""
    dev = None
    for candidate in ("/dev/sr0", "/dev/cdrom", "/dev/dvd"):
        if os.path.exists(candidate):
            dev = candidate
            break
    if not dev:
        return ("missing", "No Drive", "No optical drive detected")

    try:
        res = subprocess.run(
            ["lsblk", "-no", "LABEL", dev],
            capture_output=True,
            text=True,
            timeout=2,
        )
        label = res.stdout.strip().splitlines()[0].strip() if res.stdout.strip() else ""
    except Exception:
        label = ""

    if label:
        return ("ready", "Disc Ready", f"{label}  ({dev})")

    # Fallback: check block device sector count (> 2048 sectors = >1 MB) for unlabeled discs
    try:
        real_name = os.path.basename(os.path.realpath(dev))
        size_path = f"/sys/block/{real_name}/size"
        if os.path.exists(size_path):
            sectors = int(Path(size_path).read_text().strip() or "0")
            if sectors > 2048:
                return ("ready", "Disc Ready", f"Disc detected  ({dev})")
    except Exception:
        pass

    return ("waiting", "Empty", f"Insert a disc ({dev})")


def eject_optical_disc() -> bool:
    for cmd in (["eject", "/dev/cdrom"], ["eject"]):
        try:
            res = subprocess.run(cmd, capture_output=True, timeout=10)
            if res.returncode == 0:
                return True
        except Exception:
            continue
    return False


def format_movie_filename(movie: str, year: str, is_bluray: bool) -> str:
    quality = "- 1080p" if is_bluray else "- 480p"
    title = f"{movie.strip()} {year.strip()} {quality}"
    return title.lower().replace("_", " ") + ".mkv"


def format_duration(seconds: float) -> str:
    return f"{seconds / 60.0:.2f} min"


def format_track_duration(seconds: float | None) -> str:
    if seconds is None or seconds < 0:
        return "unknown"
    total = int(round(seconds))
    h, rem = divmod(total, 3600)
    m, s = divmod(rem, 60)
    if h > 0:
        return f"{h}h {m:02d}m {s:02d}s"
    return f"{m}m {s:02d}s"


def probe_duration_seconds(filepath: Path) -> float | None:
    if not shutil.which("ffprobe"):
        return None
    try:
        res = subprocess.run(
            [
                "ffprobe",
                "-v", "error",
                "-show_entries", "format=duration",
                "-of", "default=noprint_wrappers=1:nokey=1",
                str(filepath),
            ],
            capture_output=True,
            text=True,
            timeout=10,
        )
        val = res.stdout.strip()
        return float(val) if val else None
    except Exception:
        return None


def detect_next_episode(show_name: str, season_num: int) -> tuple[int, int]:
    """Scan TV_LIB/<show>/Season <N> for SxxEyy files. Returns (next_ep, highest_found)."""
    if not show_name.strip():
        return (1, 0)
    season_dir = Path(TV_LIB) / show_name.strip() / f"Season {season_num}"
    if not season_dir.is_dir():
        return (1, 0)
    pattern = re.compile(rf"S0*{season_num}E(\d+)", re.IGNORECASE)
    highest = 0
    try:
        for item in season_dir.iterdir():
            if item.is_file():
                m = pattern.search(item.name)
                if m:
                    highest = max(highest, int(m.group(1)))
    except OSError:
        return (1, 0)
    return (highest + 1, highest)


def format_tv_filename(show_name: str, season_num: int, ep_num: int) -> str:
    return f"{show_name.strip()} - S{season_num:02d}E{ep_num:02d}.mkv"


# Runtime filter presets: (label, min_minutes, max_minutes)
TV_FILTER_PRESETS = [
    ("Half-Hour Show (15–35 min)", 15, 35),
    ("Hour-Long Show (35–65 min)", 35, 65),
    ("All Tracks (No Filter)", 0, 0),
]


# ==========================================
# MAIN WINDOW
# ==========================================
class RipDiscWindow(Adw.ApplicationWindow):
    def __init__(self, app: Adw.Application, preset_type: str = ""):
        super().__init__(application=app, title="Rowe Disc Ripper")
        self.set_default_size(680, 740)
        self.set_size_request(540, 560)

        self.preset_type = preset_type.lower()
        self.makemkv_cmd = find_makemkv()
        self.handbrake_cmd = find_handbrake()
        self.session_rips = 0
        self.disc_ready = False
        self.is_ripping = False
        self.cancel_requested = False
        self.current_proc: subprocess.Popen | None = None
        self.rip_start_time = 0.0
        self.pulse_timer_id = 0
        self.clock_timer_id = 0
        self.should_pulse = False
        self.track_review_event: threading.Event | None = None
        self.track_review_selection: list[Path] | None = None
        self.track_check_rows: list[tuple[Gtk.CheckButton, Path, Gtk.Label]] = []
        self._review_season = 1
        self._review_start_ep = 1

        self._build_ui()
        self._refresh_dashboard()
        self._update_movie_preview()
        self._update_tv_preview()

        # Auto-refresh optical drive & free space every 2 seconds while idle
        GLib.timeout_add_seconds(2, self._periodic_refresh)

        self.connect("close-request", self._on_close_request)

    # ------------------------------------------
    # UI CONSTRUCTION
    # ------------------------------------------
    def _build_ui(self):
        self.toast_overlay = Adw.ToastOverlay()
        self.set_content(self.toast_overlay)

        toolbar_view = Adw.ToolbarView()
        self.toast_overlay.set_child(toolbar_view)

        # Header Bar
        header = Adw.HeaderBar()
        toolbar_view.add_top_bar(header)

        # Left: Eject Button
        self.eject_btn = Gtk.Button(icon_name="media-eject-symbolic")
        self.eject_btn.set_tooltip_text("Eject Optical Disc")
        self.eject_btn.connect("clicked", self._on_eject_clicked)
        header.pack_start(self.eject_btn)

        # Center: Mode Switcher (Movies / TV Shows)
        self.view_stack = Adw.ViewStack()
        self.view_switcher = Adw.ViewSwitcher()
        self.view_switcher.set_stack(self.view_stack)
        self.view_switcher.set_policy(Adw.ViewSwitcherPolicy.WIDE)
        header.set_title_widget(self.view_switcher)

        # Right: Refresh + About
        self.refresh_btn = Gtk.Button(icon_name="view-refresh-symbolic")
        self.refresh_btn.set_tooltip_text("Refresh Drive & Disk Space")
        self.refresh_btn.connect("clicked", lambda *_: self._refresh_dashboard(show_toast=True))
        header.pack_end(self.refresh_btn)

        about_btn = Gtk.Button(icon_name="help-about-symbolic")
        about_btn.set_tooltip_text("About Rowe Disc Ripper")
        about_btn.connect("clicked", self._on_about_clicked)
        header.pack_end(about_btn)

        # Dependency Warning Banner (hidden unless missing tools)
        self.dep_banner = Adw.Banner()
        missing = []
        if not self.makemkv_cmd:
            missing.append("MakeMKV (makemkvcon)")
        if not self.handbrake_cmd:
            missing.append("HandBrakeCLI")
        if missing:
            self.dep_banner.set_title(f"Missing required tool(s): {', '.join(missing)}")
            self.dep_banner.set_revealed(True)
        toolbar_view.add_top_bar(self.dep_banner)

        # Main Scrollable Content
        scrolled = Gtk.ScrolledWindow()
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        toolbar_view.set_content(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(640)
        clamp.set_margin_top(18)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(18)
        clamp.set_margin_end(18)
        scrolled.set_child(clamp)

        root_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(root_box)

        # Hero Brand Header
        root_box.append(self._build_brand_header())

        # Dashboard Group (Optical Drive + Temp Storage)
        root_box.append(self._build_dashboard_group())

        # Mode Views (Movie Mode & TV Show Mode)
        self.view_stack.add_titled_with_icon(
            self._build_movie_page(), "movie", "Movie Mode", "video-x-generic-symbolic"
        )
        self.view_stack.add_titled_with_icon(
            self._build_tv_page(), "tv", "TV Show Mode", "tv-symbolic"
        )
        root_box.append(self.view_stack)

        # Progress & Live Log Panel (revealed when a rip starts or finishes)
        self.progress_revealer = Gtk.Revealer()
        self.progress_revealer.set_transition_type(Gtk.RevealerTransitionType.SLIDE_DOWN)
        self.progress_revealer.set_reveal_child(False)
        self.progress_revealer.set_child(self._build_progress_panel())
        root_box.append(self.progress_revealer)

    def _build_brand_header(self) -> Gtk.Widget:
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        box.set_valign(Gtk.Align.CENTER)

        if ICON_PATH.exists():
            icon_img = Gtk.Image.new_from_file(str(ICON_PATH))
            icon_img.set_pixel_size(48)
        else:
            icon_img = Gtk.Image.new_from_icon_name("media-optical-symbolic")
            icon_img.set_pixel_size(44)
        box.append(icon_img)

        text_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        text_box.set_hexpand(True)

        title_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        title_lbl = Gtk.Label(label="Rowe Media Server")
        title_lbl.add_css_class("rip-title")
        title_lbl.set_xalign(0)
        title_row.append(title_lbl)

        ver_badge = Gtk.Label(label=VERSION)
        ver_badge.add_css_class("badge-pill")
        ver_badge.add_css_class("badge-neutral")
        ver_badge.set_valign(Gtk.Align.CENTER)
        title_row.append(ver_badge)

        text_box.append(title_row)

        sub_lbl = Gtk.Label(label="Disc Ripper • MakeMKV + HandBrakeCLI Pipeline")
        sub_lbl.add_css_class("rip-subtitle")
        sub_lbl.set_xalign(0)
        text_box.append(sub_lbl)

        box.append(text_box)

        self.session_badge = Gtk.Label(label="0 ripped")
        self.session_badge.add_css_class("badge-pill")
        self.session_badge.add_css_class("badge-neutral")
        self.session_badge.set_valign(Gtk.Align.CENTER)
        self.session_badge.set_visible(False)
        box.append(self.session_badge)

        return box

    def _build_dashboard_group(self) -> Gtk.Widget:
        group = Adw.PreferencesGroup(title="System Status")

        # Optical Drive Row
        self.optical_row = Adw.ActionRow(title="Optical Drive")
        self.optical_row.add_prefix(Gtk.Image.new_from_icon_name("media-optical-symbolic"))
        self.optical_badge = Gtk.Label(label="Checking...")
        self.optical_badge.add_css_class("badge-pill")
        self.optical_badge.set_valign(Gtk.Align.CENTER)
        self.optical_row.add_suffix(self.optical_badge)
        group.add(self.optical_row)

        # Temp Storage Toggle Row
        self.temp_switch = Adw.SwitchRow(
            title="Use Alternate Temp Drive",
            subtitle=f"Primary: {TEMP_DIR_MAIN}",
        )
        self.temp_switch.add_prefix(Gtk.Image.new_from_icon_name("drive-harddisk-symbolic"))
        self.temp_free_badge = Gtk.Label(label="")
        self.temp_free_badge.add_css_class("badge-pill")
        self.temp_free_badge.add_css_class("badge-neutral")
        self.temp_free_badge.set_valign(Gtk.Align.CENTER)
        self.temp_switch.add_suffix(self.temp_free_badge)
        self.temp_switch.connect("notify::active", self._on_temp_toggled)
        group.add(self.temp_switch)

        return group

    def _build_movie_page(self) -> Gtk.Widget:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)

        form_group = Adw.PreferencesGroup(
            title="Movie Details",
            description="Rips the main feature, strips extras, encodes all audio & subtitles, and files by year.",
        )

        self.movie_title_entry = Adw.EntryRow(title="Movie Title")
        self.movie_title_entry.connect("changed", lambda *_: self._update_movie_preview())
        form_group.add(self.movie_title_entry)

        self.movie_year_entry = Adw.EntryRow(title="Release Year")
        self.movie_year_entry.connect("changed", lambda *_: self._update_movie_preview())
        form_group.add(self.movie_year_entry)

        # Disc Type Combo (Blu-Ray / DVD)
        disc_types = Gtk.StringList.new(["Blu-Ray (1080p)", "DVD (480p)"])
        self.movie_type_row = Adw.ComboRow(title="Disc Format", model=disc_types)
        if self.preset_type == "d":
            self.movie_type_row.set_selected(1)
        else:
            self.movie_type_row.set_selected(0)
        self.movie_type_row.connect("notify::selected", lambda *_: self._update_movie_preview())
        form_group.add(self.movie_type_row)

        # Live Output Preview Row
        self.movie_preview_row = Adw.ActionRow(title="Output Preview")
        self.movie_preview_row.add_prefix(Gtk.Image.new_from_icon_name("folder-videos-symbolic"))
        self.movie_lib_badge = Gtk.Label()
        self.movie_lib_badge.add_css_class("badge-pill")
        self.movie_lib_badge.set_valign(Gtk.Align.CENTER)
        self.movie_preview_row.add_suffix(self.movie_lib_badge)
        form_group.add(self.movie_preview_row)

        box.append(form_group)

        # Start Movie Rip Button
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)

        self.start_movie_btn = Gtk.Button(label="Start Movie Rip")
        self.start_movie_btn.add_css_class("suggested-action")
        self.start_movie_btn.add_css_class("pill")
        self.start_movie_btn.connect("clicked", self._on_start_movie_clicked)
        btn_box.append(self.start_movie_btn)

        box.append(btn_box)
        return box

    def _build_tv_page(self) -> Gtk.Widget:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)

        form_group = Adw.PreferencesGroup(
            title="TV Show Details",
            description="Auto-names episodes as S01E01, skips extras/Play All tracks, and remembers your show across discs.",
        )

        self.tv_name_entry = Adw.EntryRow(title="TV Show Name")
        self.tv_name_entry.connect("changed", lambda *_: self._on_tv_show_or_season_changed())
        form_group.add(self.tv_name_entry)

        self.tv_season_spin = Adw.SpinRow.new_with_range(1, 99, 1)
        self.tv_season_spin.set_title("Season Number")
        self.tv_season_spin.set_value(1)
        self.tv_season_spin.connect("notify::value", lambda *_: self._on_tv_show_or_season_changed())
        form_group.add(self.tv_season_spin)

        self.tv_ep_spin = Adw.SpinRow.new_with_range(1, 999, 1)
        self.tv_ep_spin.set_title("Starting Episode")
        self.tv_ep_spin.set_subtitle("Auto-detected from existing Season folder")
        self.tv_ep_spin.set_value(1)
        self.tv_ep_spin.connect("notify::value", lambda *_: self._update_tv_preview())
        form_group.add(self.tv_ep_spin)

        filter_model = Gtk.StringList.new([p[0] for p in TV_FILTER_PRESETS])
        self.tv_filter_row = Adw.ComboRow(title="Episode Length Filter", model=filter_model)
        self.tv_filter_row.set_selected(0)
        form_group.add(self.tv_filter_row)

        self.tv_review_switch = Adw.SwitchRow(
            title="Review Tracks Before Encoding",
            subtitle="Pick extracted tracks after MakeMKV finishes (pre-filtered by length)",
        )
        self.tv_review_switch.set_active(True)
        form_group.add(self.tv_review_switch)

        # Live Output Preview Row
        self.tv_preview_row = Adw.ActionRow(title="Output Preview")
        self.tv_preview_row.add_prefix(Gtk.Image.new_from_icon_name("folder-videos-symbolic"))
        self.tv_lib_badge = Gtk.Label()
        self.tv_lib_badge.add_css_class("badge-pill")
        self.tv_lib_badge.set_valign(Gtk.Align.CENTER)
        self.tv_preview_row.add_suffix(self.tv_lib_badge)
        form_group.add(self.tv_preview_row)

        box.append(form_group)

        # Start TV Rip Button
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)

        self.start_tv_btn = Gtk.Button(label="Start TV Rip")
        self.start_tv_btn.add_css_class("suggested-action")
        self.start_tv_btn.add_css_class("pill")
        self.start_tv_btn.connect("clicked", self._on_start_tv_clicked)
        btn_box.append(self.start_tv_btn)

        box.append(btn_box)
        return box

    def _build_progress_panel(self) -> Gtk.Widget:
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        card.add_css_class("card")
        card.set_margin_top(4)

        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        inner.set_margin_top(14)
        inner.set_margin_bottom(14)
        inner.set_margin_start(16)
        inner.set_margin_end(16)
        card.append(inner)

        # Top row: Step Title + Elapsed Time + Cancel
        top_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)

        self.step_label = Gtk.Label(label="Preparing...")
        self.step_label.add_css_class("step-label")
        self.step_label.set_xalign(0)
        self.step_label.set_hexpand(True)
        top_row.append(self.step_label)

        self.elapsed_label = Gtk.Label(label="00:00")
        self.elapsed_label.add_css_class("badge-pill")
        self.elapsed_label.add_css_class("badge-neutral")
        top_row.append(self.elapsed_label)

        self.cancel_btn = Gtk.Button(label="Cancel")
        self.cancel_btn.add_css_class("destructive-action")
        self.cancel_btn.connect("clicked", self._on_cancel_clicked)
        top_row.append(self.cancel_btn)

        inner.append(top_row)

        # Detail sub-label (e.g. HandBrake FPS/ETA or current file)
        self.detail_label = Gtk.Label(label="")
        self.detail_label.add_css_class("rip-subtitle")
        self.detail_label.set_xalign(0)
        self.detail_label.set_ellipsize(3)  # PANGO_ELLIPSIZE_END
        inner.append(self.detail_label)

        # Progress bar
        self.progress_bar = Gtk.ProgressBar()
        self.progress_bar.set_show_text(True)
        inner.append(self.progress_bar)

        # Interactive Track Picker (shown after MakeMKV in TV Show Mode when review is enabled)
        self.track_review_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        self.track_review_box.set_visible(False)

        review_hdr = Gtk.Label(label="Select tracks to encode (extras & Play All unchecked automatically):")
        review_hdr.set_xalign(0)
        review_hdr.add_css_class("rip-subtitle")
        self.track_review_box.append(review_hdr)

        self.track_list_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.track_review_box.append(self.track_list_box)

        review_btns = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        review_btns.set_halign(Gtk.Align.END)
        self.encode_selected_btn = Gtk.Button(label="Encode Selected")
        self.encode_selected_btn.add_css_class("suggested-action")
        self.encode_selected_btn.add_css_class("pill")
        self.encode_selected_btn.connect("clicked", self._on_encode_selected_clicked)
        review_btns.append(self.encode_selected_btn)
        self.track_review_box.append(review_btns)

        inner.append(self.track_review_box)

        # Result summary box (shown on completion / error)
        self.result_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.result_box.set_visible(False)
        self.result_title = Gtk.Label()
        self.result_title.set_xalign(0)
        self.result_title.add_css_class("step-label")
        self.result_body = Gtk.Label()
        self.result_body.set_xalign(0)
        self.result_body.set_wrap(True)
        self.result_box.append(self.result_title)
        self.result_box.append(self.result_body)
        inner.append(self.result_box)

        # Collapsible Live Log
        self.log_expander = Gtk.Expander(label="Live Output Log")
        log_scroll = Gtk.ScrolledWindow()
        log_scroll.set_min_content_height(180)
        log_scroll.set_max_content_height(260)
        log_scroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC)

        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_cursor_visible(False)
        self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        self.log_view.add_css_class("log-view")
        self.log_buffer = self.log_view.get_buffer()

        log_scroll.set_child(self.log_view)
        self.log_expander.set_child(log_scroll)
        inner.append(self.log_expander)

        return card

    # ------------------------------------------
    # DASHBOARD & PREVIEW UPDATES
    # ------------------------------------------
    def _active_temp_dir(self) -> str:
        return TEMP_DIR_ALT if self.temp_switch.get_active() else TEMP_DIR_MAIN

    def _set_badge_style(self, widget: Gtk.Widget, style_class: str):
        for cls in ("badge-ready", "badge-waiting", "badge-error", "badge-neutral", "badge-cyan"):
            widget.remove_css_class(cls)
        widget.add_css_class(style_class)

    def _refresh_dashboard(self, show_toast: bool = False):
        # Optical status
        state, badge_text, detail = get_optical_status()
        self.disc_ready = state == "ready"
        self.optical_row.set_subtitle(detail)
        self.optical_badge.set_label(badge_text)
        if state == "ready":
            self._set_badge_style(self.optical_badge, "badge-ready")
        elif state == "waiting":
            self._set_badge_style(self.optical_badge, "badge-waiting")
        else:
            self._set_badge_style(self.optical_badge, "badge-error")

        self._update_start_buttons()

        # Temp dir & free space
        temp_dir = self._active_temp_dir()
        label_prefix = "Alternate" if self.temp_switch.get_active() else "Primary"
        self.temp_switch.set_subtitle(f"{label_prefix}: {temp_dir}")
        self.temp_free_badge.set_label(get_free_space_str(temp_dir))
        self._set_badge_style(
            self.temp_free_badge,
            "badge-waiting" if self.temp_switch.get_active() else "badge-ready",
        )

        # Library mount badges
        movie_ok = os.path.isdir(MOVIE_LIB)
        self.movie_lib_badge.set_label("Mounted" if movie_ok else "Not Found")
        self._set_badge_style(self.movie_lib_badge, "badge-ready" if movie_ok else "badge-error")

        tv_ok = os.path.isdir(TV_LIB)
        self.tv_lib_badge.set_label("Mounted" if tv_ok else "Not Found")
        self._set_badge_style(self.tv_lib_badge, "badge-ready" if tv_ok else "badge-error")

        if show_toast:
            self._show_toast("Drive and storage status refreshed")

    def _periodic_refresh(self) -> bool:
        if not self.is_ripping:
            self._refresh_dashboard(show_toast=False)
        return True

    def _on_temp_toggled(self, *_):
        self._refresh_dashboard(show_toast=False)

    def _update_movie_preview(self):
        movie = self.movie_title_entry.get_text().strip() or "movie title"
        year = self.movie_year_entry.get_text().strip() or "YYYY"
        is_bluray = self.movie_type_row.get_selected() == 0
        fname = format_movie_filename(movie, year, is_bluray)
        self.movie_preview_row.set_subtitle(f"{MOVIE_LIB}/{year}/{fname}")

    def _on_tv_show_or_season_changed(self):
        show = self.tv_name_entry.get_text().strip()
        season = int(self.tv_season_spin.get_value())
        next_ep, highest = detect_next_episode(show, season)
        self.tv_ep_spin.set_value(next_ep)
        if highest > 0:
            self.tv_ep_spin.set_subtitle(f"Auto-detected: continuing after S{season:02d}E{highest:02d}")
        else:
            self.tv_ep_spin.set_subtitle("Auto-detected from existing Season folder")
        self._update_tv_preview()

    def _update_tv_preview(self):
        show = self.tv_name_entry.get_text().strip() or "Show Name"
        season = int(self.tv_season_spin.get_value())
        start_ep = int(self.tv_ep_spin.get_value())
        first_name = format_tv_filename(show, season, start_ep)
        self.tv_preview_row.set_subtitle(f"{TV_LIB}/{show}/Season {season}/{first_name} ...")

    def _show_toast(self, msg: str):
        toast = Adw.Toast.new(msg)
        toast.set_timeout(3)
        self.toast_overlay.add_toast(toast)

    # ------------------------------------------
    # BUTTON HANDLERS
    # ------------------------------------------
    def _on_eject_clicked(self, *_):
        if self.is_ripping:
            self._show_toast("Wait for the current rip to finish before ejecting")
            return

        def worker():
            ok = eject_optical_disc()
            GLib.idle_add(self._after_eject, ok)

        threading.Thread(target=worker, daemon=True).start()

    def _after_eject(self, ok: bool):
        self._show_toast("Disc tray ejected" if ok else "Could not eject disc automatically")
        self._refresh_dashboard()

    def _on_about_clicked(self, *_):
        about = Adw.AboutDialog(
            application_name="Rowe Disc Ripper",
            version=VERSION,
            comments="Native Linux GUI for the Rowe Media Server MakeMKV + HandBrakeCLI ripping pipeline.",
            developer_name="Rowe Media Server",
        )
        about.present(self)

    def _on_close_request(self, *_):
        if not self.is_ripping:
            return False
        dialog = Adw.AlertDialog(
            heading="Rip in Progress",
            body="A disc rip is currently running. Cancel the rip and close the window?",
        )
        dialog.add_response("stay", "Keep Running")
        dialog.add_response("quit", "Cancel & Quit")
        dialog.set_response_appearance("quit", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.connect("response", self._on_close_dialog_response)
        dialog.present(self)
        return True

    def _on_close_dialog_response(self, _dialog, response):
        if response == "quit":
            self._terminate_active_process()
            self.is_ripping = False
            self.close()

    def _on_cancel_clicked(self, *_):
        if not self.is_ripping:
            return
        dialog = Adw.AlertDialog(
            heading="Cancel Current Rip?",
            body="This will stop the active MakeMKV or HandBrakeCLI process.",
        )
        dialog.add_response("continue", "Keep Ripping")
        dialog.add_response("cancel", "Stop Rip")
        dialog.set_response_appearance("cancel", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.connect("response", self._on_cancel_dialog_response)
        dialog.present(self)

    def _on_cancel_dialog_response(self, _dialog, response):
        if response == "cancel":
            self.cancel_requested = True
            self._terminate_active_process()
            if self.track_review_event:
                self.track_review_selection = []
                self.track_review_event.set()
            self._append_log("\n--- Rip cancelled by user ---\n")

    def _terminate_active_process(self):
        proc = self.current_proc
        if proc and proc.poll() is None:
            try:
                proc.terminate()
            except Exception:
                pass

    # ------------------------------------------
    # RIPPING STATE & UI LOCKING
    # ------------------------------------------
    def _update_start_buttons(self):
        if self.is_ripping:
            self.start_movie_btn.set_sensitive(False)
            self.start_tv_btn.set_sensitive(False)
            return

        has_tools = bool(self.makemkv_cmd) and bool(self.handbrake_cmd)
        can_start = self.disc_ready and has_tools
        self.start_movie_btn.set_sensitive(can_start)
        self.start_tv_btn.set_sensitive(can_start)

        if not has_tools:
            self.start_movie_btn.set_label("Missing Tools")
            self.start_tv_btn.set_label("Missing Tools")
            self.start_movie_btn.set_tooltip_text("MakeMKV and HandBrakeCLI are required")
            self.start_tv_btn.set_tooltip_text("MakeMKV and HandBrakeCLI are required")
        elif not self.disc_ready:
            self.start_movie_btn.set_label("Insert Disc to Rip")
            self.start_tv_btn.set_label("Insert Disc to Rip")
            self.start_movie_btn.set_tooltip_text("Waiting for a disc to be recognized in the optical drive")
            self.start_tv_btn.set_tooltip_text("Waiting for a disc to be recognized in the optical drive")
        else:
            self.start_movie_btn.set_label("Start Movie Rip")
            self.start_tv_btn.set_label("Start TV Rip")
            self.start_movie_btn.set_tooltip_text("")
            self.start_tv_btn.set_tooltip_text("")

    def _set_controls_enabled(self, enabled: bool):
        self.temp_switch.set_sensitive(enabled)
        self.eject_btn.set_sensitive(enabled)
        self.view_switcher.set_sensitive(enabled)
        self.movie_title_entry.set_sensitive(enabled)
        self.movie_year_entry.set_sensitive(enabled)
        self.movie_type_row.set_sensitive(enabled)
        self.tv_name_entry.set_sensitive(enabled)
        self.tv_season_spin.set_sensitive(enabled)
        self.tv_ep_spin.set_sensitive(enabled)
        self.tv_filter_row.set_sensitive(enabled)
        self.tv_review_switch.set_sensitive(enabled)
        self._update_start_buttons()

    def _begin_rip_ui(self):
        self.is_ripping = True
        self.cancel_requested = False
        self.rip_start_time = time.monotonic()
        self._set_controls_enabled(False)
        self.cancel_btn.set_visible(True)
        self.cancel_btn.set_sensitive(True)
        self.track_review_box.set_visible(False)
        self.result_box.set_visible(False)
        self.result_box.remove_css_class("complete-card")
        self.result_box.remove_css_class("error-card")
        self.log_buffer.set_text("")
        self.progress_bar.set_fraction(0.0)
        self.progress_bar.set_text("Starting...")
        self.elapsed_label.set_label("00:00")
        self.progress_revealer.set_reveal_child(True)

        self.should_pulse = True
        self.pulse_timer_id = GLib.timeout_add(120, self._tick_pulse)
        self.clock_timer_id = GLib.timeout_add_seconds(1, self._tick_clock)

    def _end_rip_ui(self, success: bool, title: str, body: str):
        self.is_ripping = False
        self.should_pulse = False
        if self.pulse_timer_id:
            GLib.source_remove(self.pulse_timer_id)
            self.pulse_timer_id = 0
        if self.clock_timer_id:
            GLib.source_remove(self.clock_timer_id)
            self.clock_timer_id = 0

        self._set_controls_enabled(True)
        self.cancel_btn.set_visible(False)
        self.track_review_box.set_visible(False)

        if success:
            self.progress_bar.set_fraction(1.0)
            self.progress_bar.set_text("100%")
            self.session_rips += 1
            self.session_badge.set_label(f"{self.session_rips} ripped")
            self._set_badge_style(self.session_badge, "badge-ready")
            self.session_badge.set_visible(True)
            self.result_box.add_css_class("complete-card")
        else:
            self.result_box.add_css_class("error-card")

        self.result_title.set_label(title)
        self.result_body.set_label(body)
        self.result_box.set_visible(True)
        self._refresh_dashboard()
        self._show_toast(title)

    def _tick_pulse(self) -> bool:
        if not self.is_ripping:
            return False
        if self.should_pulse:
            self.progress_bar.pulse()
        return True

    def _tick_clock(self) -> bool:
        if not self.is_ripping:
            return False
        elapsed = int(time.monotonic() - self.rip_start_time)
        mins, secs = divmod(elapsed, 60)
        self.elapsed_label.set_label(f"{mins:02d}:{secs:02d}")
        return True

    def _set_step(self, step: int, total: int, label: str, detail: str = "", pulse: bool = True):
        def apply():
            self.step_label.set_label(f"Step {step}/{total} • {label}")
            self.detail_label.set_label(detail)
            self.should_pulse = pulse
            if pulse:
                self.progress_bar.set_text(label)

        GLib.idle_add(apply)

    def _set_progress(self, fraction: float, text: str, detail: str | None = None):
        def apply():
            self.should_pulse = False
            self.progress_bar.set_fraction(max(0.0, min(1.0, fraction)))
            self.progress_bar.set_text(text)
            if detail is not None:
                self.detail_label.set_label(detail)

        GLib.idle_add(apply)

    def _append_log(self, text: str):
        def apply():
            end_iter = self.log_buffer.get_end_iter()
            self.log_buffer.insert(end_iter, text)
            mark = self.log_buffer.create_mark(None, self.log_buffer.get_end_iter(), False)
            self.log_view.scroll_to_mark(mark, 0.0, True, 0.0, 1.0)

        GLib.idle_add(apply)

    # ------------------------------------------
    # SUBPROCESS RUNNER WITH LIVE PARSING
    # ------------------------------------------
    def _run_subprocess(self, cmd: list[str], parser=None) -> int:
        self._append_log(f"$ {' '.join(cmd)}\n")
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
            errors="replace",
        )
        self.current_proc = proc

        assert proc.stdout is not None
        buf = ""
        while True:
            ch = proc.stdout.read(1)
            if not ch:
                break
            if ch in ("\n", "\r"):
                line = buf.strip()
                buf = ""
                if line:
                    if parser:
                        parser(line)
                    # Avoid flooding log with rapid \r progress ticks
                    if ch == "\n" or not line.startswith("Encoding: task"):
                        self._append_log(line + "\n")
            else:
                buf += ch

        if buf.strip():
            self._append_log(buf.strip() + "\n")

        rc = proc.wait()
        self.current_proc = None
        return rc

    def _make_handbrake_parser(self, prefix: str = ""):
        hb_re = re.compile(
            r"Encoding:\s*task\s+\d+\s+of\s+\d+,\s*([0-9.]+)\s*%(?:.*?\(([0-9.]+\s*fps).*?ETA\s*([0-9hms]+))?"
        )

        def parse(line: str):
            m = hb_re.search(line)
            if m:
                pct = float(m.group(1))
                fps = m.group(2) or ""
                eta = m.group(3) or ""
                extra = " • ".join(p for p in (fps, f"ETA {eta}" if eta else "") if p)
                label = f"{prefix}{pct:.1f}%"
                self._set_progress(pct / 100.0, label, extra or line)

        return parse

    # ------------------------------------------
    # MOVIE RIP WORKFLOW
    # ------------------------------------------
    def _on_start_movie_clicked(self, *_):
        if not self.makemkv_cmd or not self.handbrake_cmd:
            self._show_toast("Install MakeMKV and HandBrakeCLI before ripping")
            return

        state, _, _ = get_optical_status()
        if state != "ready":
            self._refresh_dashboard()
            self._show_toast("No disc recognized — insert a disc first")
            return

        movie = self.movie_title_entry.get_text().strip()
        year = self.movie_year_entry.get_text().strip()
        if not movie:
            self._show_toast("Please enter a Movie Title")
            self.movie_title_entry.grab_focus()
            return
        if not year:
            self._show_toast("Please enter a Release Year")
            self.movie_year_entry.grab_focus()
            return

        is_bluray = self.movie_type_row.get_selected() == 0
        temp_dir = self._active_temp_dir()

        self._begin_rip_ui()
        threading.Thread(
            target=self._movie_worker,
            args=(movie, year, is_bluray, temp_dir),
            daemon=True,
        ).start()

    def _movie_worker(self, movie: str, year: str, is_bluray: bool, temp_dir: str):
        start_total = time.monotonic()
        try:
            os.makedirs(temp_dir, exist_ok=True)
            out_name = format_movie_filename(movie, year, is_bluray)
            out_file = os.path.join(temp_dir, out_name)
            year_dir = os.path.join(MOVIE_LIB, year)

            # Step 1: MakeMKV
            self._set_step(1, 5, "Extracting tracks with MakeMKV", f"Temp dir: {temp_dir}", pulse=True)
            rc = self._run_subprocess([self.makemkv_cmd, "mkv", "disc:0", "all", temp_dir])
            if self.cancel_requested:
                GLib.idle_add(self._end_rip_ui, False, "Rip Cancelled", "Stopped during MakeMKV extraction.")
                return
            if rc != 0:
                GLib.idle_add(self._end_rip_ui, False, "MakeMKV Failed", f"MakeMKV exited with code {rc}. Check the log for details.")
                return
            mkv_time = format_duration(time.monotonic() - start_total)

            # Step 2: Select largest MKV & remove extras
            self._set_step(2, 5, "Selecting main feature & removing extras", pulse=True)
            mkvs = list(Path(temp_dir).glob("*.mkv"))
            if not mkvs:
                GLib.idle_add(self._end_rip_ui, False, "No Tracks Found", f"No .mkv files were extracted into {temp_dir}.")
                return
            main_file = max(mkvs, key=lambda p: p.stat().st_size)
            self._append_log(f"Selected main feature: {main_file.name}\n")
            for extra in mkvs:
                if extra != main_file:
                    extra.unlink(missing_ok=True)

            # Step 3: Eject disc
            self._set_step(3, 5, "Ejecting disc", f"Main feature: {main_file.name}", pulse=True)
            eject_optical_disc()

            # Step 4: HandBrakeCLI
            self._set_step(4, 5, "Transcoding with HandBrakeCLI", f"Encoding {out_name}", pulse=False)
            hb_start = time.monotonic()
            rc = self._run_subprocess(
                [
                    self.handbrake_cmd,
                    "-i", str(main_file),
                    "-o", out_file,
                    "--all-subtitles",
                    "--audio", "1,1,2,3,4,5,6,7,8,9,10,11",
                ],
                parser=self._make_handbrake_parser(),
            )
            if self.cancel_requested:
                GLib.idle_add(self._end_rip_ui, False, "Rip Cancelled", "Stopped during HandBrake transcoding.")
                return
            if rc != 0:
                GLib.idle_add(self._end_rip_ui, False, "HandBrake Failed", f"HandBrakeCLI exited with code {rc}. Check the log for details.")
                return
            hb_time = format_duration(time.monotonic() - hb_start)

            # Step 5: Move to library & clean up
            self._set_step(5, 5, "Moving movie to library & cleaning up", year_dir, pulse=True)
            os.makedirs(year_dir, exist_ok=True)
            dest_path = os.path.join(year_dir, out_name)
            try:
                shutil.move(out_file, dest_path)
                move_ok = True
                self._append_log(f"Moved to {dest_path}\n")
            except Exception as e:
                move_ok = False
                self._append_log(f"Move error: {e}\n")

            if move_ok:
                for item in Path(temp_dir).iterdir():
                    if item.is_file():
                        item.unlink(missing_ok=True)
                total_time = format_duration(time.monotonic() - start_total)
                summary = (
                    f"Output: {dest_path}\n"
                    f"MakeMKV: {mkv_time}  •  HandBrake: {hb_time}  •  Total: {total_time}"
                )
                GLib.idle_add(self._end_rip_ui, True, "Movie Complete — Popcorn Ready!", summary)
            else:
                GLib.idle_add(
                    self._end_rip_ui,
                    False,
                    "Move Failed (Temp Files Preserved)",
                    f"Could not move {out_file} to {year_dir}. Your encoded file is still safe in {temp_dir}.",
                )
        except Exception as exc:
            GLib.idle_add(self._end_rip_ui, False, "Unexpected Error", str(exc))

    # ------------------------------------------
    # INTERACTIVE TRACK REVIEW (TV MODE)
    # ------------------------------------------
    def _show_track_review(
        self,
        tracks: list[tuple[Path, float | None, int, bool]],
        season_num: int,
        start_ep: int,
    ):
        self._review_season = season_num
        self._review_start_ep = start_ep
        self.track_check_rows.clear()

        child = self.track_list_box.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self.track_list_box.remove(child)
            child = nxt

        for path, dur_sec, size_bytes, prechecked in tracks:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            chk = Gtk.CheckButton()
            chk.set_active(prechecked)
            chk.connect("toggled", lambda *_: self._refresh_review_labels())
            row.append(chk)

            size_mb = size_bytes / (1024 * 1024)
            dur_str = format_track_duration(dur_sec)
            info_lbl = Gtk.Label(label=f"{path.name}  •  {dur_str}  •  {size_mb:.0f} MB")
            info_lbl.set_xalign(0)
            info_lbl.set_hexpand(True)
            info_lbl.add_css_class("mono-preview")
            row.append(info_lbl)

            ep_badge = Gtk.Label()
            ep_badge.add_css_class("badge-pill")
            row.append(ep_badge)

            self.track_list_box.append(row)
            self.track_check_rows.append((chk, path, ep_badge))

        self._refresh_review_labels()
        self.should_pulse = False
        self.progress_bar.set_fraction(0.25)
        self.progress_bar.set_text("Waiting for track selection")
        self.track_review_box.set_visible(True)

    def _refresh_review_labels(self):
        ep = self._review_start_ep
        count = 0
        for chk, _path, badge in self.track_check_rows:
            if chk.get_active():
                badge.set_label(f"S{self._review_season:02d}E{ep:02d}")
                self._set_badge_style(badge, "badge-ready")
                ep += 1
                count += 1
            else:
                badge.set_label("Skip")
                self._set_badge_style(badge, "badge-neutral")
        self.encode_selected_btn.set_label(f"Encode Selected ({count})")
        self.encode_selected_btn.set_sensitive(count > 0)

    def _on_encode_selected_clicked(self, *_):
        selected = [path for chk, path, _ in self.track_check_rows if chk.get_active()]
        self.track_review_selection = selected
        self.track_review_box.set_visible(False)
        if self.track_review_event:
            self.track_review_event.set()

    # ------------------------------------------
    # TV SHOW RIP WORKFLOW
    # ------------------------------------------
    def _on_start_tv_clicked(self, *_):
        if not self.makemkv_cmd or not self.handbrake_cmd:
            self._show_toast("Install MakeMKV and HandBrakeCLI before ripping")
            return

        state, _, _ = get_optical_status()
        if state != "ready":
            self._refresh_dashboard()
            self._show_toast("No disc recognized — insert a disc first")
            return

        show_name = self.tv_name_entry.get_text().strip()
        if not show_name:
            self._show_toast("Please enter a TV Show Name")
            self.tv_name_entry.grab_focus()
            return

        season_num = int(self.tv_season_spin.get_value())
        start_ep = int(self.tv_ep_spin.get_value())
        filter_idx = self.tv_filter_row.get_selected()
        _, min_min, max_min = TV_FILTER_PRESETS[filter_idx]
        review_tracks = self.tv_review_switch.get_active()
        temp_dir = self._active_temp_dir()

        self._begin_rip_ui()
        threading.Thread(
            target=self._tv_worker,
            args=(show_name, season_num, start_ep, min_min, max_min, review_tracks, temp_dir),
            daemon=True,
        ).start()

    def _tv_worker(
        self,
        show_name: str,
        season_num: int,
        start_ep: int,
        min_min: int,
        max_min: int,
        review_tracks: bool,
        temp_dir: str,
    ):
        start_total = time.monotonic()
        try:
            os.makedirs(temp_dir, exist_ok=True)
            season_folder = os.path.join(TV_LIB, show_name, f"Season {season_num}")
            os.makedirs(season_folder, exist_ok=True)

            # Step 1: MakeMKV
            self._set_step(1, 4, "Extracting tracks with MakeMKV", f"Temp dir: {temp_dir}", pulse=True)
            rc = self._run_subprocess([self.makemkv_cmd, "mkv", "disc:0", "all", temp_dir])
            if self.cancel_requested:
                GLib.idle_add(self._end_rip_ui, False, "Rip Cancelled", "Stopped during MakeMKV extraction.")
                return
            if rc != 0:
                GLib.idle_add(self._end_rip_ui, False, "MakeMKV Failed", f"MakeMKV exited with code {rc}. Check the log for details.")
                return
            mkv_time = format_duration(time.monotonic() - start_total)

            # Step 2: Eject disc & inspect tracks
            self._set_step(2, 4, "Ejecting disc & inspecting tracks", pulse=True)
            eject_optical_disc()

            mkvs = sorted(Path(temp_dir).glob("*.mkv"))
            if not mkvs:
                GLib.idle_add(self._end_rip_ui, False, "No Tracks Found", f"No .mkv files were extracted into {temp_dir}.")
                return

            # Probe durations and apply runtime filter
            inspected: list[tuple[Path, float | None, int, bool]] = []
            for p in mkvs:
                dur = probe_duration_seconds(p)
                size = p.stat().st_size
                if min_min == 0 and max_min == 0:
                    matched = True
                elif dur is None:
                    matched = True
                else:
                    dur_min = dur / 60.0
                    matched = (min_min <= dur_min <= max_min)
                inspected.append((p, dur, size, matched))
                self._append_log(
                    f"Track: {p.name} ({format_track_duration(dur)}) -> {'KEEP' if matched else 'SKIP'}\n"
                )

            if review_tracks:
                self._set_step(
                    3,
                    4,
                    "Review tracks before encoding",
                    "Check/uncheck tracks below, then click Encode Selected",
                    pulse=False,
                )
                self.track_review_event = threading.Event()
                self.track_review_selection = None
                GLib.idle_add(self._show_track_review, inspected, season_num, start_ep)
                self.track_review_event.wait()
                self.track_review_event = None
                if self.cancel_requested:
                    GLib.idle_add(self._end_rip_ui, False, "Rip Cancelled", "Cancelled during track selection.")
                    return
                selected_mkvs = self.track_review_selection or []
            else:
                selected_mkvs = [p for p, _, _, matched in inspected if matched]

            if not selected_mkvs:
                GLib.idle_add(
                    self._end_rip_ui,
                    False,
                    "No Matching Episodes",
                    "No tracks matched the episode length filter. Temp files were kept so you can inspect them.",
                )
                return

            # Step 3: Transcode selected tracks as SxxEyy
            total_tracks = len(selected_mkvs)
            ep_num = start_ep
            for idx, src_file in enumerate(selected_mkvs, start=1):
                out_name = format_tv_filename(show_name, season_num, ep_num)
                out_file = os.path.join(temp_dir, out_name)
                self._set_step(
                    3,
                    4,
                    f"Transcoding episode {idx} of {total_tracks}",
                    out_name,
                    pulse=False,
                )
                rc = self._run_subprocess(
                    [
                        self.handbrake_cmd,
                        "-i", str(src_file),
                        "-o", out_file,
                        "--all-subtitles",
                        "--audio", "1,1,2,3,4,5,6,7,8,9,10,11",
                    ],
                    parser=self._make_handbrake_parser(prefix=f"S{season_num:02d}E{ep_num:02d} ({idx}/{total_tracks}) • "),
                )
                if self.cancel_requested:
                    GLib.idle_add(self._end_rip_ui, False, "Rip Cancelled", f"Stopped during episode S{season_num:02d}E{ep_num:02d}.")
                    return
                if rc != 0:
                    GLib.idle_add(self._end_rip_ui, False, "HandBrake Failed", f"HandBrakeCLI exited with code {rc} on {out_name}.")
                    return

                dest_path = os.path.join(season_folder, out_name)
                shutil.move(out_file, dest_path)
                self._append_log(f"Moved to {dest_path}\n")
                ep_num += 1

            # Step 4: Clean up temp files
            self._set_step(4, 4, "Cleaning up temporary files", temp_dir, pulse=True)
            for item in Path(temp_dir).iterdir():
                if item.is_file():
                    item.unlink(missing_ok=True)

            total_time = format_duration(time.monotonic() - start_total)
            end_ep = ep_num - 1
            ep_range = f"S{season_num:02d}E{start_ep:02d}–E{end_ep:02d}" if total_tracks > 1 else f"S{season_num:02d}E{start_ep:02d}"
            summary = (
                f"{show_name} — {ep_range} ({total_tracks} episode(s))\n"
                f"MakeMKV: {mkv_time}  •  Total: {total_time}"
            )
            # Auto-advance starting episode for batch season ripping
            GLib.idle_add(self._on_tv_show_or_season_changed)
            GLib.idle_add(self._end_rip_ui, True, "TV Disc Complete — Binge-Ready!", summary)
        except Exception as exc:
            GLib.idle_add(self._end_rip_ui, False, "Unexpected Error", str(exc))


# ==========================================
# APPLICATION ENTRYPOINT
# ==========================================
class RipDiscApp(Adw.Application):
    def __init__(self, preset_type: str = ""):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.NON_UNIQUE)
        self.preset_type = preset_type

    def do_activate(self):
        provider = Gtk.CssProvider()
        provider.load_from_string(APP_CSS)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

        win = self.props.active_window
        if not win:
            win = RipDiscWindow(self, preset_type=self.preset_type)
        win.present()


def main():
    parser = argparse.ArgumentParser(description="Rowe Disc Ripper GUI (Linux)")
    parser.add_argument("--type", dest="preset_type", default="", help="Pre-select disc type: b (Blu-Ray) or d (DVD)")
    args, remaining = parser.parse_known_args()

    app = RipDiscApp(preset_type=args.preset_type)
    sys.exit(app.run([sys.argv[0]] + remaining))


if __name__ == "__main__":
    main()
