#!/usr/bin/env bash
set -euo pipefail

# Apple-style Dynamic Island (Liquid Glass) for Kali Linux XFCE + X11
# - Sleek pill floating at top center of the screen
# - Smooth animated expand/collapse on hover or click
# - Shows live clock, battery, music/media controls (playerctl), volume, and quick actions
#   (Spotlight, Split Screen, Lock)

MODE="dark"
DO_RESTORE=0

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --restore) DO_RESTORE=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-dynamic-island.sh [OPTIONS]

Options:
  --dark       Tema pill gelap obsidian glass (default, paling mirip Apple)
  --light      Tema pill frosted light glass
  --restore    Hentikan dan hapus Dynamic Island + autostart
  -h, --help   Tampilkan bantuan ini
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg"
      exit 1
      ;;
  esac
done

if [ "$DO_RESTORE" -eq 1 ]; then
  pkill -f "liquid-island-app" 2>/dev/null || true
  rm -f "$HOME/.local/bin/liquid-island" \
        "$HOME/.local/bin/liquid-island-app" \
        "$HOME/.config/autostart/liquid-island.desktop"
  echo "Selesai! Dynamic Island telah dihentikan dan dihapus."
  exit 0
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE)."
  exit 1
fi

echo "[1/4] Memasang dependensi ringan (python3-gi, cairo, playerctl)..."
if ! find /var/lib/apt/lists -maxdepth 1 -type f -mmin -60 2>/dev/null | grep -q .; then
  sudo apt-get update
fi

PKGS=(python3-gi gir1.2-gtk-3.0 python3-gi-cairo)
for opt in playerctl pulseaudio-utils; do
  cand="$(apt-cache policy "$opt" 2>/dev/null | awk '/Candidate:/ {print $2}')"
  if [ -n "$cand" ] && [ "$cand" != "(none)" ]; then
    PKGS+=("$opt")
  fi
done
sudo apt-get install -y "${PKGS[@]}"

mkdir -p "$HOME/.local/bin" "$HOME/.config/autostart"

echo "[2/4] Membuat aplikasi Dynamic Island (~/.local/bin/liquid-island-app)..."
cat > "$HOME/.local/bin/liquid-island-app" <<'PY'
#!/usr/bin/env python3
"""Apple-style Dynamic Island for XFCE / X11 with Liquid Glass styling."""

import datetime
import glob
import math
import os
import shutil
import subprocess

import cairo
import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk

MODE = os.environ.get("ISLAND_MODE", "dark")
TOP_MARGIN = int(os.environ.get("ISLAND_TOP_MARGIN", "4"))

COLLAPSED_W, COLLAPSED_H, COLLAPSED_R = 196, 30, 15
EXPANDED_W, EXPANDED_H, EXPANDED_R = 390, 134, 26


def run_cmd(args, timeout=0.6):
    try:
        r = subprocess.run(
            args,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=timeout,
        )
        return r.stdout.strip() if r.returncode == 0 else ""
    except Exception:
        return ""


def get_battery():
    for path in sorted(glob.glob("/sys/class/power_supply/BAT*")):
        try:
            cap = int(open(os.path.join(path, "capacity")).read().strip())
            status = open(os.path.join(path, "status")).read().strip()
            return cap, status
        except Exception:
            continue
    return None, None


def get_volume():
    if shutil.which("wpctl"):
        out = run_cmd(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
        if "Volume:" in out:
            try:
                val = float(out.split("Volume:")[1].split()[0])
                muted = "MUTED" in out
                return min(100, int(round(val * 100))), muted
            except Exception:
                pass
    if shutil.which("pactl"):
        out = run_cmd(["pactl", "get-sink-volume", "@DEFAULT_SINK@"])
        if "%" in out:
            try:
                pct = int(out.split("%")[0].split("/")[-1].strip())
                mute_out = run_cmd(["pactl", "get-sink-mute", "@DEFAULT_SINK@"])
                return min(100, pct), ("yes" in mute_out.lower())
            except Exception:
                pass
    return None, False


def set_volume(pct):
    pct = max(0, min(100, int(pct)))
    if shutil.which("wpctl"):
        subprocess.Popen(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{pct}%"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif shutil.which("pactl"):
        subprocess.Popen(["pactl", "set-sink-volume", "@DEFAULT_SINK@", f"{pct}%"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def get_media():
    if not shutil.which("playerctl"):
        return None
    status = run_cmd(["playerctl", "status"])
    if status not in ("Playing", "Paused"):
        return None
    meta = run_cmd(["playerctl", "metadata", "--format", "{{title}}\t{{artist}}"])
    parts = meta.split("\t", 1)
    title = parts[0].strip() if parts else ""
    artist = parts[1].strip() if len(parts) > 1 else ""
    if not title:
        title = "Media"
    return {
        "status": status,
        "title": title,
        "artist": artist,
    }


def rounded_rect(ctx, x, y, w, h, r):
    r = max(1.0, min(r, w / 2.0, h / 2.0))
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()


class DynamicIsland(Gtk.Window):
    def __init__(self):
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.set_title("Liquid Island")
        self.set_wmclass("liquid-island", "Liquid-island")
        self.set_decorated(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_keep_above(True)
        self.set_accept_focus(False)
        self.set_app_paintable(True)
        self.set_resizable(False)
        self.set_type_hint(Gdk.WindowTypeHint.DOCK)

        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)

        self.expanded = False
        self.cur_w = float(COLLAPSED_W)
        self.cur_h = float(COLLAPSED_H)
        self.cur_r = float(COLLAPSED_R)
        self.anim_id = None
        self.collapse_timer = None
        self.media = None
        self.pulse_phase = 0.0

        self._apply_css()
        self._build_ui()

        self.add_events(
            Gdk.EventMask.ENTER_NOTIFY_MASK
            | Gdk.EventMask.LEAVE_NOTIFY_MASK
            | Gdk.EventMask.BUTTON_PRESS_MASK
        )
        self.connect("draw", self.on_draw)
        self.connect("enter-notify-event", self.on_enter)
        self.connect("leave-notify-event", self.on_leave)
        self.connect("button-press-event", self.on_button_press)

        self.refresh_state()
        self.show_all()
        self.expanded_box.hide()
        self._apply_geometry()

        GLib.timeout_add_seconds(2, self.refresh_state)
        GLib.timeout_add(120, self._tick_pulse)

    def _apply_css(self):
        if MODE == "light":
            fg = "rgba(18, 22, 34, 0.94)"
            fg_dim = "rgba(38, 46, 68, 0.68)"
            btn_bg = "rgba(0, 0, 0, 0.07)"
            btn_hover = "rgba(0, 110, 255, 0.18)"
        else:
            fg = "rgba(246, 248, 255, 0.96)"
            fg_dim = "rgba(205, 214, 236, 0.68)"
            btn_bg = "rgba(255, 255, 255, 0.10)"
            btn_hover = "rgba(255, 255, 255, 0.22)"

        css = f"""
        .island-title {{
            color: {fg};
            font-size: 12px;
            font-weight: 700;
        }}
        .island-dim {{
            color: {fg_dim};
            font-size: 10px;
        }}
        .island-compact {{
            color: {fg};
            font-size: 11px;
            font-weight: 600;
        }}
        .island-btn {{
            color: {fg};
            background: {btn_bg};
            border: 1px solid rgba(255, 255, 255, 0.14);
            border-radius: 10px;
            padding: 3px 9px;
            font-size: 11px;
            font-weight: 600;
            min-height: 22px;
        }}
        .island-btn:hover {{
            background: {btn_hover};
        }}
        scale trough {{
            background: {btn_bg};
            border-radius: 6px;
            min-height: 5px;
        }}
        scale highlight {{
            background: rgba(110, 180, 255, 0.92);
            border-radius: 6px;
        }}
        scale slider {{
            background: {fg};
            border-radius: 8px;
            min-width: 12px;
            min-height: 12px;
            margin: -4px 0;
        }}
        """.encode("utf-8")
        provider = Gtk.CssProvider()
        provider.load_from_data(css)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def _build_ui(self):
        self.root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.add(self.root)

        # Collapsed pill row
        self.compact_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.compact_box.set_margin_start(14)
        self.compact_box.set_margin_end(14)
        self.compact_box.set_valign(Gtk.Align.CENTER)
        self.compact_box.set_size_request(-1, COLLAPSED_H)

        self.compact_left = Gtk.Label(label="●")
        self.compact_left.get_style_context().add_class("island-compact")
        self.compact_left.set_ellipsize(3)  # PANGO_ELLIPSIZE_END
        self.compact_left.set_halign(Gtk.Align.START)

        self.compact_right = Gtk.Label(label="")
        self.compact_right.get_style_context().add_class("island-compact")
        self.compact_right.set_halign(Gtk.Align.END)

        self.compact_box.pack_start(self.compact_left, True, True, 0)
        self.compact_box.pack_end(self.compact_right, False, False, 0)

        # Expanded card content
        self.expanded_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        self.expanded_box.set_margin_top(12)
        self.expanded_box.set_margin_bottom(12)
        self.expanded_box.set_margin_start(16)
        self.expanded_box.set_margin_end(16)

        # Top row: Date/Time + Battery
        top_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.lbl_clock = Gtk.Label(label="")
        self.lbl_clock.get_style_context().add_class("island-title")
        self.lbl_clock.set_halign(Gtk.Align.START)
        self.lbl_bat = Gtk.Label(label="")
        self.lbl_bat.get_style_context().add_class("island-dim")
        self.lbl_bat.set_halign(Gtk.Align.END)
        top_row.pack_start(self.lbl_clock, True, True, 0)
        top_row.pack_end(self.lbl_bat, False, False, 0)
        self.expanded_box.pack_start(top_row, False, False, 0)

        # Middle row: Media info + Prev / Play-Pause / Next
        media_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        info_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        self.lbl_track = Gtk.Label(label="Tidak ada media diputar")
        self.lbl_track.get_style_context().add_class("island-title")
        self.lbl_track.set_halign(Gtk.Align.START)
        self.lbl_track.set_ellipsize(3)
        self.lbl_track.set_max_width_chars(24)

        self.lbl_artist = Gtk.Label(label="Liquid Island")
        self.lbl_artist.get_style_context().add_class("island-dim")
        self.lbl_artist.set_halign(Gtk.Align.START)
        self.lbl_artist.set_ellipsize(3)
        self.lbl_artist.set_max_width_chars(26)

        info_col.pack_start(self.lbl_track, False, False, 0)
        info_col.pack_start(self.lbl_artist, False, False, 0)
        media_row.pack_start(info_col, True, True, 0)

        ctrl_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        for text, cmd in (("⏮", "previous"), ("⏯", "play-pause"), ("⏭", "next")):
            b = Gtk.Button(label=text)
            b.set_relief(Gtk.ReliefStyle.NONE)
            b.get_style_context().add_class("island-btn")
            b.set_focus_on_click(False)
            b.connect("clicked", lambda _w, c=cmd: self._media_cmd(c))
            ctrl_box.pack_start(b, False, False, 0)
        media_row.pack_end(ctrl_box, False, False, 0)
        self.expanded_box.pack_start(media_row, False, False, 0)

        # Bottom row: Volume slider + quick actions
        bot_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.vol_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 2)
        self.vol_scale.set_draw_value(False)
        self.vol_scale.set_size_request(130, -1)
        self._vol_updating = False
        self.vol_scale.connect("value-changed", self._on_vol_changed)
        bot_row.pack_start(self.vol_scale, True, True, 0)

        for label, action in (
            ("Search", os.path.expanduser("~/.local/bin/spotlight-glass")),
            ("Tile", os.path.expanduser("~/.local/bin/liquid-tile")),
            ("Lock", "xflock4"),
        ):
            b = Gtk.Button(label=label)
            b.set_relief(Gtk.ReliefStyle.NONE)
            b.get_style_context().add_class("island-btn")
            b.set_focus_on_click(False)
            b.connect("clicked", lambda _w, a=action: self._launch(a))
            bot_row.pack_start(b, False, False, 0)
        self.expanded_box.pack_start(bot_row, False, False, 0)

        self.root.pack_start(self.compact_box, True, True, 0)
        self.root.pack_start(self.expanded_box, True, True, 0)

    def _media_cmd(self, cmd):
        if shutil.which("playerctl"):
            subprocess.Popen(["playerctl", cmd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            GLib.timeout_add(250, self.refresh_state)

    def _on_vol_changed(self, scale):
        if not self._vol_updating:
            set_volume(scale.get_value())

    def _launch(self, path_or_cmd):
        self.set_expanded(False)
        if os.path.isfile(path_or_cmd) or shutil.which(path_or_cmd):
            subprocess.Popen([path_or_cmd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def _tick_pulse(self):
        if self.media and self.media.get("status") == "Playing" and not self.expanded:
            self.pulse_phase += 0.35
            self.queue_draw()
        return True

    def refresh_state(self):
        now = datetime.datetime.now()
        self.lbl_clock.set_text(now.strftime("%a, %d %b  •  %H:%M"))

        cap, status = get_battery()
        if cap is not None:
            icon = "⚡" if status == "Charging" else ""
            self.lbl_bat.set_text(f"{icon}{cap}%")
            bat_short = f"{icon}{cap}%"
        else:
            self.lbl_bat.set_text("")
            bat_short = ""

        self.media = get_media()
        if self.media:
            title = self.media["title"]
            artist = self.media["artist"] or self.media["status"]
            self.lbl_track.set_text(title)
            self.lbl_artist.set_text(artist)
            self.compact_left.set_text(f"♪ {title[:16]}")
            self.compact_right.set_text(now.strftime("%H:%M"))
        else:
            self.lbl_track.set_text("Tidak ada media diputar")
            self.lbl_artist.set_text("Liquid Island")
            self.compact_left.set_text(now.strftime("%H:%M"))
            self.compact_right.set_text(bat_short)

        vol, _muted = get_volume()
        if vol is not None:
            self._vol_updating = True
            self.vol_scale.set_value(vol)
            self._vol_updating = False
        return True

    def set_expanded(self, state):
        if self.expanded == state:
            return
        self.expanded = state
        if state:
            self.compact_box.hide()
            self.expanded_box.show_all()
            self.refresh_state()
        else:
            self.expanded_box.hide()
            self.compact_box.show_all()

        if self.anim_id is None:
            self.anim_id = GLib.timeout_add(16, self._animate)

    def _animate(self):
        tw = float(EXPANDED_W if self.expanded else COLLAPSED_W)
        th = float(EXPANDED_H if self.expanded else COLLAPSED_H)
        tr = float(EXPANDED_R if self.expanded else COLLAPSED_R)
        speed = 0.28
        self.cur_w += (tw - self.cur_w) * speed
        self.cur_h += (th - self.cur_h) * speed
        self.cur_r += (tr - self.cur_r) * speed
        done = abs(tw - self.cur_w) < 0.6 and abs(th - self.cur_h) < 0.6
        if done:
            self.cur_w, self.cur_h, self.cur_r = tw, th, tr
        self._apply_geometry()
        self.queue_draw()
        if done:
            self.anim_id = None
            return False
        return True

    def _apply_geometry(self):
        w = int(round(self.cur_w))
        h = int(round(self.cur_h))
        display = Gdk.Display.get_default()
        mon = display.get_primary_monitor() or display.get_monitor(0)
        geo = mon.get_geometry()
        x = geo.x + (geo.width - w) // 2
        y = geo.y + TOP_MARGIN
        self.resize(w, h)
        self.move(x, y)

    def on_enter(self, _widget, _event):
        if self.collapse_timer is not None:
            GLib.source_remove(self.collapse_timer)
            self.collapse_timer = None
        self.set_expanded(True)
        return False

    def on_leave(self, _widget, event):
        if event.detail == Gdk.NotifyType.INFERIOR:
            return False
        if self.collapse_timer is not None:
            GLib.source_remove(self.collapse_timer)
        self.collapse_timer = GLib.timeout_add(220, self._do_collapse)
        return False

    def _do_collapse(self):
        self.collapse_timer = None
        self.set_expanded(False)
        return False

    def on_button_press(self, _widget, event):
        if event.button == 3:
            menu = Gtk.Menu()
            quit_item = Gtk.MenuItem(label="Tutup Dynamic Island")
            quit_item.connect("activate", lambda *_: Gtk.main_quit())
            menu.append(quit_item)
            menu.show_all()
            menu.popup_at_pointer(event)
            return True
        if event.button == 1 and not self.expanded:
            self.set_expanded(True)
        return False

    def on_draw(self, widget, ctx):
        ctx.set_operator(cairo.OPERATOR_SOURCE)
        ctx.set_source_rgba(0, 0, 0, 0)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        w = widget.get_allocated_width()
        h = widget.get_allocated_height()
        rounded_rect(ctx, 1, 1, w - 2, h - 2, self.cur_r)
        if MODE == "light":
            ctx.set_source_rgba(0.96, 0.97, 1.0, 0.84)
            ctx.fill_preserve()
            ctx.set_source_rgba(1.0, 1.0, 1.0, 0.92)
        else:
            ctx.set_source_rgba(0.05, 0.06, 0.09, 0.90)
            ctx.fill_preserve()
            ctx.set_source_rgba(1.0, 1.0, 1.0, 0.24)
        ctx.set_line_width(1.2)
        ctx.stroke()

        # Subtle pulsing music indicator dot when playing & collapsed
        if self.media and self.media.get("status") == "Playing" and not self.expanded:
            alpha = 0.55 + 0.45 * math.sin(self.pulse_phase)
            ctx.arc(w - 60, h / 2.0, 3.0, 0, 2 * math.pi)
            ctx.set_source_rgba(0.45, 0.82, 1.0, alpha)
            ctx.fill()

        return False


if __name__ == "__main__":
    win = DynamicIsland()
    win.connect("destroy", Gtk.main_quit)
    Gtk.main()
PY
chmod +x "$HOME/.local/bin/liquid-island-app"

cat > "$HOME/.local/bin/liquid-island" <<EOF
#!/usr/bin/env bash
export ISLAND_MODE="${MODE}"
export ISLAND_TOP_MARGIN="4"
exec python3 "$HOME/.local/bin/liquid-island-app"
EOF
chmod +x "$HOME/.local/bin/liquid-island"

echo "[3/4] Mengecualikan Dynamic Island dari double-clip Picom..."
PICOM_CONF="$HOME/.config/picom/picom.conf"
if [ -f "$PICOM_CONF" ]; then
  python3 - "$PICOM_CONF" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()

changed = False
for block, entry in (
    ("opacity-rule", '"100:class_g = \'Liquid-island\'"'),
    ("rounded-corners-exclude", '"class_g = \'Liquid-island\'"'),
    ("blur-background-exclude", '"class_g = \'Liquid-island\'"'),
    ("shadow-exclude", '"class_g = \'Liquid-island\'"'),
):
    m = re.search(rf'({block}\s*=\s*\[)(.*?)(\];)', text, flags=re.S)
    if m and entry not in m.group(2):
        new_body = m.group(1) + f'\n  {entry},' + m.group(2) + m.group(3)
        text = text[:m.start()] + new_body + text[m.end():]
        changed = True

if changed:
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
PY
  if pgrep -x picom >/dev/null 2>&1; then
    killall picom 2>/dev/null || true
    sleep 0.3
    picom --config "$PICOM_CONF" -b >/dev/null 2>&1 || true
  fi
fi

echo "[4/4] Mengaktifkan autostart & menjalankan Dynamic Island..."
cat > "$HOME/.config/autostart/liquid-island.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Liquid Dynamic Island
Comment=Apple-style Dynamic Island pill with media controls & quick actions
Exec=$HOME/.local/bin/liquid-island
Terminal=false
Hidden=false
X-GNOME-Autostart-enabled=true
EOF

pkill -f "liquid-island-app" 2>/dev/null || true
sleep 0.3
nohup "$HOME/.local/bin/liquid-island" >/dev/null 2>&1 &

cat <<EOF

Selesai! Dynamic Island sudah aktif di tengah atas layar.
- Arahkan mouse (hover) ke pill di atas untuk membuka animasi Dynamic Island:
  - Jam & tanggal + persen baterai
  - Kontrol musik/media (Spotify, YouTube, VLC, mpv via playerctl)
  - Slider volume
  - Tombol cepat: Search (Spotlight), Tile (bagi layar), Lock
- Klik kanan pill -> "Tutup Dynamic Island" jika ingin menutup sementara.
- Untuk menghapus kapan saja:
    bash "$(cd "$(dirname "$0")" && pwd)/install-dynamic-island.sh" --restore
EOF
