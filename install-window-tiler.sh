#!/usr/bin/env bash
set -euo pipefail

# macOS-style Visual Window Tiling Picker (Liquid Glass) for Kali Linux XFCE + X11
# Features:
# - Visual mini-screen layout thumbnails (1/2, 1/4, 2/3, 1/3, Center, Maximize)
# - Live translucent Liquid Glass hover preview overlay on the desktop
# - Respects topbar & dock (uses monitor workarea) + clean 8px macOS gaps
# - Shortcut: Super + Z (visual layout picker, like macOS/Win11 Snap Layouts)
# - Bonus: Super + Left/Right/Up/Down for instant keyboard snapping

SHORTCUT="<Super>z"
SHORTCUT_LABEL="Super + Z"
GAP=8
MODE="dark"

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --alt-z)
      SHORTCUT="<Alt>z"
      SHORTCUT_LABEL="Alt + Z"
      ;;
    --gap=*) GAP="${arg#*=}" ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-window-tiler.sh [OPTIONS]

Options:
  --dark       Tema picker Dark Liquid Glass (default)
  --light      Tema picker Light Liquid Glass
  --alt-z      Pakai shortcut Alt + Z (default: Super + Z)
  --gap=PX     Jarak antar jendela dalam px (default: 8)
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

if ! command -v apt-get >/dev/null 2>&1 || ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE)."
  exit 1
fi

echo "[1/3] Memasang dependensi ringan (wmctrl, xdotool, python3-gi, cairo)..."
if ! find /var/lib/apt/lists -maxdepth 1 -type f -mmin -60 2>/dev/null | grep -q .; then
  sudo apt-get update
fi
sudo apt-get install -y wmctrl xdotool python3-gi gir1.2-gtk-3.0 python3-gi-cairo

mkdir -p "$HOME/.local/bin"

echo "[2/3] Membuat Liquid Glass Visual Window Tiler (~/.local/bin/liquid-tile-picker)..."
cat > "$HOME/.local/bin/liquid-tile-picker" <<'PY'
#!/usr/bin/env python3
"""macOS-style visual window tiling picker with live hover preview (Liquid Glass)."""

import os
import subprocess
import sys

import cairo
import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, Gtk

GAP = int(os.environ.get("TILE_GAP", "8"))
MODE = os.environ.get("TILE_MODE", "dark")

# Layout definitions: (label, x_frac, y_frac, w_frac, h_frac, row, col, maximize)
LAYOUTS = [
    ("Kiri ½",       0.0,   0.0,   0.5,    1.0,    0, 0, False),
    ("Kanan ½",      0.5,   0.0,   0.5,    1.0,    0, 1, False),
    ("Atas ½",       0.0,   0.0,   1.0,    0.5,    0, 2, False),
    ("Bawah ½",      0.0,   0.5,   1.0,    0.5,    0, 3, False),

    ("Kiri Atas",    0.0,   0.0,   0.5,    0.5,    1, 0, False),
    ("Kanan Atas",   0.5,   0.0,   0.5,    0.5,    1, 1, False),
    ("Kiri Bawah",   0.0,   0.5,   0.5,    0.5,    1, 2, False),
    ("Kanan Bawah",  0.5,   0.5,   0.5,    0.5,    1, 3, False),

    ("Kiri ⅔",       0.0,   0.0,   2 / 3,  1.0,    2, 0, False),
    ("Kanan ⅓",      2 / 3, 0.0,   1 / 3,  1.0,    2, 1, False),
    ("Tengah ¾",     0.125, 0.08,  0.75,   0.84,   2, 2, False),
    ("Maximize",     0.0,   0.0,   1.0,    1.0,    2, 3, True),
]


def get_active_window_id():
    try:
        out = subprocess.check_output(["xdotool", "getactivewindow"], text=True).strip()
        if out.isdigit():
            return int(out)
    except Exception:
        pass
    return None


def get_frame_extents(wid):
    try:
        out = subprocess.check_output(
            ["xprop", "-id", str(wid), "_NET_FRAME_EXTENTS"],
            stderr=subprocess.DEVNULL,
            text=True,
        )
        if "=" in out:
            nums = [int(x.strip()) for x in out.split("=", 1)[1].split(",")]
            if len(nums) == 4:
                return nums  # left, right, top, bottom
    except Exception:
        pass
    return [0, 0, 0, 0]


def get_workarea_at_pointer():
    display = Gdk.Display.get_default()
    seat = display.get_default_seat()
    pointer = seat.get_pointer()
    _, px, py = pointer.get_position()
    monitor = display.get_monitor_at_point(px, py)
    wa = monitor.get_workarea()
    return wa.x, wa.y, wa.width, wa.height, px, py


def compute_rect(wa, layout, gap=GAP):
    wx, wy, ww, wh = wa
    _, fx, fy, fw, fh, _, _, is_max = layout
    if is_max:
        return wx, wy, ww, wh
    x = int(round(wx + fx * ww + gap))
    y = int(round(wy + fy * wh + gap))
    right = int(round(wx + (fx + fw) * ww - gap))
    bottom = int(round(wy + (fy + fh) * wh - gap))
    return x, y, max(200, right - x), max(150, bottom - y)


def apply_layout(wid, wa, layout):
    if wid is None:
        return
    hex_id = hex(wid)
    is_max = layout[7]

    # Always remove maximized/fullscreen first so X11 obeys geometry changes
    subprocess.run(
        ["wmctrl", "-i", "-r", hex_id, "-b", "remove,maximized_vert,maximized_horz"],
        stderr=subprocess.DEVNULL,
    )

    if is_max:
        subprocess.run(
            ["wmctrl", "-i", "-r", hex_id, "-b", "add,maximized_vert,maximized_horz"],
            stderr=subprocess.DEVNULL,
        )
    else:
        tx, ty, tw, th = compute_rect(wa, layout)
        left, right, top, bottom = get_frame_extents(wid)
        adj_w = max(200, tw - (left + right))
        adj_h = max(150, th - (top + bottom))
        subprocess.run(
            ["wmctrl", "-i", "-r", hex_id, "-e", f"0,{tx},{ty},{adj_w},{adj_h}"],
            stderr=subprocess.DEVNULL,
        )

    subprocess.run(["wmctrl", "-i", "-a", hex_id], stderr=subprocess.DEVNULL)


def rounded_rect(ctx, x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -1.5707963, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, 1.5707963)
    ctx.arc(x + r, y + h - r, r, 1.5707963, 3.1415926)
    ctx.arc(x + r, y + r, r, 3.1415926, 4.7123889)
    ctx.close_path()


class PreviewOverlay(Gtk.Window):
    """Translucent Liquid Glass overlay showing exact snap zone on hover."""

    def __init__(self):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.set_app_paintable(True)
        self.set_accept_focus(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_decorated(False)
        self.set_type_hint(Gdk.WindowTypeHint.DOCK)
        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)
        self.connect("draw", self.on_draw)
        self.connect("realize", self.on_realize)

    def on_realize(self, _widget):
        # Make completely click-through so hovering picker buttons never flickers
        region = cairo.Region(cairo.RectangleInt(0, 0, 0, 0))
        self.get_window().input_shape_combine_region(region, 0, 0)

    def show_rect(self, x, y, w, h):
        self.move(x, y)
        self.resize(w, h)
        self.show_all()
        self.queue_draw()

    def on_draw(self, widget, ctx):
        ctx.set_operator(cairo.OPERATOR_SOURCE)
        ctx.set_source_rgba(0, 0, 0, 0)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        w = widget.get_allocated_width()
        h = widget.get_allocated_height()
        rounded_rect(ctx, 2, 2, w - 4, h - 4, 14)
        ctx.set_source_rgba(0.45, 0.72, 1.0, 0.22)
        ctx.fill_preserve()
        ctx.set_line_width(2.0)
        ctx.set_source_rgba(0.65, 0.85, 1.0, 0.72)
        ctx.stroke()
        return False


class LayoutButton(Gtk.Button):
    def __init__(self, layout, on_hover, on_pick):
        super().__init__()
        self.layout = layout
        self.hovered = False
        self.set_relief(Gtk.ReliefStyle.NONE)
        self.set_focus_on_click(False)
        self.set_size_request(92, 68)
        self.set_tooltip_text(layout[0])

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.canvas = Gtk.DrawingArea()
        self.canvas.set_size_request(76, 44)
        self.canvas.connect("draw", self.on_draw_thumb)

        lbl = Gtk.Label(label=layout[0])
        lbl.get_style_context().add_class("tile-label")

        box.pack_start(self.canvas, True, True, 0)
        box.pack_start(lbl, False, False, 0)
        self.add(box)

        self.connect("enter-notify-event", lambda *_: self._set_hover(True, on_hover))
        self.connect("leave-notify-event", lambda *_: self._set_hover(False, on_hover))
        self.connect("clicked", lambda *_: on_pick(self.layout))

    def _set_hover(self, state, cb):
        self.hovered = state
        self.canvas.queue_draw()
        cb(self.layout if state else None)
        return False

    def on_draw_thumb(self, widget, ctx):
        w = widget.get_allocated_width()
        h = widget.get_allocated_height()
        _, fx, fy, fw, fh, _, _, _ = self.layout

        # Outer mini-screen frame
        rounded_rect(ctx, 2, 2, w - 4, h - 4, 6)
        if MODE == "light":
            ctx.set_source_rgba(0.10, 0.14, 0.22, 0.10)
            ctx.fill_preserve()
            ctx.set_source_rgba(0.10, 0.14, 0.22, 0.26)
        else:
            ctx.set_source_rgba(1.0, 1.0, 1.0, 0.08)
            ctx.fill_preserve()
            ctx.set_source_rgba(1.0, 1.0, 1.0, 0.24)
        ctx.set_line_width(1.2)
        ctx.stroke()

        # Inner highlighted snap zone
        pad = 5
        ix = pad + fx * (w - 2 * pad)
        iy = pad + fy * (h - 2 * pad)
        iw = fw * (w - 2 * pad)
        ih = fh * (h - 2 * pad)
        rounded_rect(ctx, ix + 1, iy + 1, max(4, iw - 2), max(4, ih - 2), 4)
        if self.hovered:
            ctx.set_source_rgba(0.45, 0.74, 1.0, 0.90)
        elif MODE == "light":
            ctx.set_source_rgba(0.10, 0.45, 0.95, 0.50)
        else:
            ctx.set_source_rgba(0.55, 0.78, 1.0, 0.52)
        ctx.fill()
        return False


class TilePicker(Gtk.Window):
    def __init__(self, target_wid, workarea, px, py):
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.target_wid = target_wid
        self.workarea = workarea
        self.preview = PreviewOverlay()

        self.set_title("Liquid Tile Picker")
        self.set_decorated(False)
        self.set_keep_above(True)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_app_paintable(True)
        self.set_resizable(False)
        self.set_type_hint(Gdk.WindowTypeHint.DIALOG)

        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)

        self._apply_css()

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        outer.set_margin_top(12)
        outer.set_margin_bottom(12)
        outer.set_margin_start(12)
        outer.set_margin_end(12)

        header = Gtk.Label(label="Pilih Posisi Jendela  (Hover untuk preview • Esc batal)")
        header.get_style_context().add_class("tile-header")
        header.set_halign(Gtk.Align.START)
        outer.pack_start(header, False, False, 0)

        grid = Gtk.Grid()
        grid.set_row_spacing(6)
        grid.set_column_spacing(6)
        for layout in LAYOUTS:
            btn = LayoutButton(layout, self.on_hover, self.on_pick)
            grid.attach(btn, layout[6], layout[5], 1, 1)
        outer.pack_start(grid, False, False, 0)

        self.add(outer)
        self.connect("draw", self.on_draw_bg)
        self.connect("key-press-event", self.on_key)
        self.connect("focus-out-event", lambda *_: self.quit())
        self.connect("destroy", lambda *_: self.preview.destroy())

        self.show_all()
        alloc = self.get_allocation()
        wx, wy, ww, wh = workarea
        win_x = max(wx + 8, min(px - alloc.width // 2, wx + ww - alloc.width - 8))
        win_y = max(wy + 8, min(py - 20, wy + wh - alloc.height - 8))
        self.move(win_x, win_y)
        self.present()

    def _apply_css(self):
        fg = "rgba(24, 28, 40, 0.92)" if MODE == "light" else "rgba(245, 248, 255, 0.95)"
        fg_dim = "rgba(40, 48, 68, 0.72)" if MODE == "light" else "rgba(215, 224, 245, 0.72)"
        hover_bg = "rgba(0, 110, 255, 0.16)" if MODE == "light" else "rgba(255, 255, 255, 0.14)"
        css = f"""
        .tile-header {{
            color: {fg_dim};
            font-size: 11px;
            font-weight: 600;
            margin-left: 4px;
        }}
        .tile-label {{
            color: {fg};
            font-size: 10px;
        }}
        button {{
            border-radius: 10px;
            border: 1px solid transparent;
            background: transparent;
            padding: 4px;
        }}
        button:hover {{
            background: {hover_bg};
            border: 1px solid rgba(255, 255, 255, 0.28);
        }}
        """.encode("utf-8")
        provider = Gtk.CssProvider()
        provider.load_from_data(css)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def on_draw_bg(self, widget, ctx):
        ctx.set_operator(cairo.OPERATOR_SOURCE)
        ctx.set_source_rgba(0, 0, 0, 0)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        w = widget.get_allocated_width()
        h = widget.get_allocated_height()
        rounded_rect(ctx, 1, 1, w - 2, h - 2, 18)
        if MODE == "light":
            ctx.set_source_rgba(0.96, 0.97, 1.0, 0.80)
            ctx.fill_preserve()
            ctx.set_source_rgba(1.0, 1.0, 1.0, 0.88)
        else:
            ctx.set_source_rgba(0.09, 0.11, 0.16, 0.78)
            ctx.fill_preserve()
            ctx.set_source_rgba(1.0, 1.0, 1.0, 0.26)
        ctx.set_line_width(1.2)
        ctx.stroke()
        return False

    def on_hover(self, layout):
        if layout is None:
            self.preview.hide()
        else:
            x, y, w, h = compute_rect(self.workarea, layout)
            self.preview.show_rect(x, y, w, h)
            # Keep picker window raised above preview overlay
            self.get_window().raise_()

    def on_pick(self, layout):
        self.preview.hide()
        self.hide()
        apply_layout(self.target_wid, self.workarea, layout)
        self.quit()

    def on_key(self, _widget, event):
        if event.keyval == Gdk.KEY_Escape:
            self.quit()
            return True
        return False

    def quit(self):
        self.preview.destroy()
        Gtk.main_quit()


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "picker"
    wid = get_active_window_id()
    wa_x, wa_y, wa_w, wa_h, px, py = get_workarea_at_pointer()
    wa = (wa_x, wa_y, wa_w, wa_h)

    quick_map = {
        "left": LAYOUTS[0],
        "right": LAYOUTS[1],
        "top": LAYOUTS[2],
        "bottom": LAYOUTS[3],
        "center": LAYOUTS[10],
        "max": LAYOUTS[11],
    }
    if mode in quick_map:
        apply_layout(wid, wa, quick_map[mode])
        return

    TilePicker(wid, wa, px, py)
    Gtk.main()


if __name__ == "__main__":
    main()
PY
chmod +x "$HOME/.local/bin/liquid-tile-picker"

# Tiny wrapper passing configured gap & mode
cat > "$HOME/.local/bin/liquid-tile" <<EOF
#!/usr/bin/env bash
export TILE_GAP="${GAP}"
export TILE_MODE="${MODE}"
exec python3 "$HOME/.local/bin/liquid-tile-picker" "\${1:-picker}"
EOF
chmod +x "$HOME/.local/bin/liquid-tile"

echo "[3/3] Mengatur shortcut keyboard + edge snapping..."
set_shortcut() {
  local key="$1"
  local cmd="$2"
  xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$key" -n -t string -s "$cmd" 2>/dev/null || \
    xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$key" -s "$cmd"
}

set_shortcut "$SHORTCUT" "$HOME/.local/bin/liquid-tile picker"
set_shortcut "<Super>Left" "$HOME/.local/bin/liquid-tile left"
set_shortcut "<Super>Right" "$HOME/.local/bin/liquid-tile right"
set_shortcut "<Super>Up" "$HOME/.local/bin/liquid-tile max"
set_shortcut "<Super>Down" "$HOME/.local/bin/liquid-tile center"

# Enable XFCE drag-to-edge tiling too
xfconf-query -c xfwm4 -p /general/tile_on_move -s true 2>/dev/null || \
  xfconf-query -c xfwm4 -p /general/tile_on_move -n -t bool -s true || true

# Exclude our picker & overlay from Picom forced opacity/corners so cairo glass renders cleanly
PICOM_CONF="$HOME/.config/picom/picom.conf"
if [ -f "$PICOM_CONF" ]; then
  python3 - "$PICOM_CONF" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()

changed = False
for block, entry in (
    ("opacity-rule", '"100:class_g = \'Liquid-tile-picker\'"'),
    ("rounded-corners-exclude", '"class_g = \'Liquid-tile-picker\'"'),
    ("shadow-exclude", '"name = \'Liquid Tile Picker\'"'),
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

cat <<EOF

Selesai! Visual Window Tiler ala macOS (dengan gambar layout & hover preview) sudah aktif.

Cara pakai:
- Menu visual + hover preview : tekan ${SHORTCUT_LABEL} (hover tiap kotak untuk melihat preview biru kaca, klik untuk langsung membagi layar!)
- Shortcut cepat langsung     :
    Super + Panah Kiri   -> Kiri ½
    Super + Panah Kanan  -> Kanan ½
    Super + Panah Atas   -> Maximize
    Super + Panah Bawah  -> Tengah ¾
- Drag ke tepi layar juga aktif (tile_on_move = true).
EOF
