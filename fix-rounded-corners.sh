#!/usr/bin/env bash
set -euo pipefail

# Fix clipped / non-native rounded corners on XFCE + X11 + Picom
# - Sets a natural radius matching GTK themes (default: 12px)
# - Excludes maximized, fullscreen, menus, popups, tooltips, Plank, and CSD apps
#   (_GTK_FRAME_EXTENTS) so Picom never slices buttons, tabs, or native rounded corners
# - Cleans up forced GTK3 border-radius clipping in ~/.config/gtk-3.0/gtk.css

RADIUS=12

for arg in "$@"; do
  case "$arg" in
    --radius=*) RADIUS="${arg#*=}" ;;
    -h|--help)
      cat <<'EOF'
Usage: ./fix-rounded-corners.sh [OPTIONS]

Options:
  --radius=PX   Radius sudut jendela dalam px (default: 12; saran: 8-12)
  -h, --help    Tampilkan bantuan ini
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg"
      exit 1
      ;;
  esac
done

BACKUP_DIR="$HOME/.config/liquid-glass-backup"
PICOM_CONF="$HOME/.config/picom/picom.conf"
GTK_CSS="$HOME/.config/gtk-3.0/gtk.css"
mkdir -p "$BACKUP_DIR" "$HOME/.config/picom" "$HOME/.config/gtk-3.0"

echo "[1/3] Membackup picom.conf & gtk.css..."
[ -f "$PICOM_CONF" ] && cp -a "$PICOM_CONF" "$BACKUP_DIR/picom.conf.before-corners"
[ -f "$GTK_CSS" ] && cp -a "$GTK_CSS" "$BACKUP_DIR/gtk.css.before-corners"

echo "[2/3] Mengatur sudut membulat natural (${RADIUS}px) tanpa memotong UI aplikasi..."
cat > "$PICOM_CONF" <<EOF
#################################
#            Backend            #
#################################
backend = "glx";
vsync = true;
glx-no-stencil = true;
glx-no-rebind-pixmap = true;
use-damage = true;

#################################
#   Natural Rounded Corners     #
#################################
corner-radius = ${RADIUS};
detect-rounded-corners = true;

# Hindari memotong UI aplikasi: jangan paksa radius pada jendela maximized,
# fullscreen, menu/popup, tooltip, dock Plank, dan app CSD yang sudah punya
# sudut native dari tema GTK (_GTK_FRAME_EXTENTS).
rounded-corners-exclude = [
  "window_type = 'desktop'",
  "window_type = 'dock'",
  "window_type = 'tooltip'",
  "window_type = 'popup_menu'",
  "window_type = 'dropdown_menu'",
  "window_type = 'menu'",
  "window_type = 'combo'",
  "window_type = 'notification'",
  "window_type = 'utility'",
  "window_type = 'toolbar'",
  "window_type = 'dnd'",
  "class_g = 'Plank'",
  "fullscreen",
  "_NET_WM_STATE@:32a *= '_NET_WM_STATE_MAXIMIZED_VERT'",
  "_NET_WM_STATE@:32a *= '_NET_WM_STATE_MAXIMIZED_HORZ'",
  "_GTK_FRAME_EXTENTS@:c"
];

#################################
#     Liquid Glass Blur         #
#################################
blur-method = "dual_kawase";
blur-strength = 7;
blur-background = true;
blur-background-frame = false;
blur-background-fixed = true;
blur-background-exclude = [
  "window_type = 'desktop'",
  "window_type = 'tooltip'",
  "class_g = 'slop'",
  "class_g = 'Plank'",
  "_GTK_FRAME_EXTENTS@:c"
];

#################################
#         Transparency          #
#################################
inactive-opacity = 0.92;
active-opacity = 1.0;
frame-opacity = 0.90;
inactive-opacity-override = false;

opacity-rule = [
  "100:class_g = 'Rofi'",
  "100:class_g = 'Plank'",
  "100:class_g = 'qterminal'",
  "100:class_g = 'QTerminal'",
  "100:class_g = 'Xfce4-terminal'",
  "100:class_g = 'Firefox'",
  "100:class_g = 'firefox'",
  "100:class_g = 'firefox-esr'",
  "100:class_g = 'Google-chrome'",
  "100:class_g = 'Chromium'",
  "100:class_g = 'mpv'",
  "100:class_g = 'vlc'",
  "90:class_g = 'Thunar'",
  "94:class_g = 'Xfce4-panel'",
  "94:window_type = 'popup_menu'",
  "94:window_type = 'dropdown_menu'"
];

#################################
#           Shadows             #
#################################
shadow = true;
shadow-radius = 18;
shadow-opacity = 0.36;
shadow-offset-x = -16;
shadow-offset-y = -12;
shadow-exclude = [
  "name = 'Notification'",
  "class_g = 'Conky'",
  "class_g ?= 'Notify-osd'",
  "class_g = 'Cairo-clock'",
  "class_g = 'Plank'",
  "fullscreen",
  "_GTK_FRAME_EXTENTS@:c"
];

#################################
#            Fading             #
#################################
fading = true;
fade-in-step = 0.04;
fade-out-step = 0.04;
fade-delta = 5;

detect-client-opacity = true;
detect-transient = true;
mark-wmwin-focused = true;
mark-ovredir-focused = true;

wintypes:
{
  tooltip = { fade = true; shadow = true; opacity = 0.92; focus = true; full-shadow = false; };
  dock = { shadow = false; clip-shadow-above = true; };
  dnd = { shadow = false; };
  popup_menu = { opacity = 0.94; shadow = true; };
  dropdown_menu = { opacity = 0.94; shadow = true; };
  menu = { opacity = 0.94; shadow = true; };
};
EOF

# Clean forced GTK3 window-frame / decoration radius override that clips CSD apps
if [ -f "$GTK_CSS" ]; then
  python3 - "$GTK_CSS" "$RADIUS" <<'PY'
import re, sys
path, radius = sys.argv[1], sys.argv[2]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()

# Remove the forced window-frame/decoration clipping block inside LIQUID GLASS
text = re.sub(
    r'window-frame,\s*\.window-frame:backdrop,\s*decoration\s*\{[^}]*\}\s*',
    '',
    text,
    flags=re.S,
)
# Also remove border-radius inside any stray decoration rule in our block
text = re.sub(
    r'(\.xfce4-panel\s*\{[^}]*?border-radius:\s*)\d+px',
    rf'\g<1>{radius}px',
    text,
    flags=re.S,
)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
PY
fi

echo "[3/3] Merestart Picom..."
killall picom 2>/dev/null || true
sleep 0.4
if picom --config "$PICOM_CONF" -b; then
  echo "  -> Picom aktif dengan sudut natural ${RADIUS}px."
else
  echo "PERINGATAN: Picom gagal start! Mengembalikan backup..."
  [ -f "$BACKUP_DIR/picom.conf.before-corners" ] && cp -a "$BACKUP_DIR/picom.conf.before-corners" "$PICOM_CONF"
  picom --config "$PICOM_CONF" -b >/dev/null 2>&1 || true
  exit 1
fi

xfce4-panel -r >/dev/null 2>&1 || true

cat <<EOF

Selesai! Sudut jendela sekarang lebih natural (${RADIUS}px) dan tidak memotong:
- Jendela maximized & fullscreen
- Menu, dropdown, popup, tooltip, dan dock Plank
- Aplikasi CSD/GTK (menggunakan sudut native dari tema MacTahoe/WhiteSur)

Catatan tambahan:
- Kalau masih ada sudut yang sedikit kepotong di aplikasi tertentu, coba radius lebih kecil:
    bash ~/Projects/liquid-glass/fix-rounded-corners.sh --radius=8
  atau --radius=10
- Untuk Firefox/Chrome agar sudutnya paling native, aktifkan:
  - Firefox: Settings -> Customize Toolbar -> biarkan "Title Bar" tidak dicentang.
  - Chrome/Chromium: Settings -> Appearance -> matikan "Use system title bar and borders".
EOF
