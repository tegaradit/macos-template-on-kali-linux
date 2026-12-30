#!/usr/bin/env bash
set -euo pipefail

# Liquid Glass Theme Installer for Kali Linux / Debian (XFCE + X11)
# Safe, reversible, and keeps backups of your original settings.

MODE="dark"
WITH_DOCK=0

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --with-dock) WITH_DOCK=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-liquid-glass.sh [OPTIONS]

Options:
  --dark       Install Dark Liquid Glass (default)
  --light      Install Light Liquid Glass
  --with-dock  Also install Plank dock for macOS-style floating glass dock
  -h, --help   Show this help message
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg"
      exit 1
      ;;
  esac
done

# Ensure we are running on the real host (not inside a snap sandbox)
if ! command -v apt-get >/dev/null 2>&1 || ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE), bukan di dalam sandbox snap."
  exit 1
fi

BACKUP_DIR="$HOME/.config/liquid-glass-backup/$(date +%Y%m%d-%H%M%S)"
WORK_DIR="$HOME/.cache/liquid-glass-src"
mkdir -p "$BACKUP_DIR" "$WORK_DIR" "$HOME/.config/picom" "$HOME/.config/gtk-3.0" "$HOME/.config/autostart" "$HOME/.themes" "$HOME/.local/share/icons"

echo "[1/7] Membackup konfigurasi XFCE saat ini ke: $BACKUP_DIR"
{
  echo "GTK_THEME=$(xfconf-query -c xsettings -p /Net/ThemeName 2>/dev/null || true)"
  echo "ICON_THEME=$(xfconf-query -c xsettings -p /Net/IconThemeName 2>/dev/null || true)"
  echo "WM_THEME=$(xfconf-query -c xfwm4 -p /general/theme 2>/dev/null || true)"
  echo "USE_COMPOSITING=$(xfconf-query -c xfwm4 -p /general/use_compositing 2>/dev/null || echo true)"
  echo "TERM_BG_MODE=$(xfconf-query -c xfce4-terminal -p /background-mode 2>/dev/null || true)"
  echo "TERM_BG_DARK=$(xfconf-query -c xfce4-terminal -p /background-darkness 2>/dev/null || true)"
} > "$BACKUP_DIR/xfconf.env"

[ -f "$HOME/.config/picom/picom.conf" ] && cp -a "$HOME/.config/picom/picom.conf" "$BACKUP_DIR/picom.conf"
[ -f "$HOME/.config/gtk-3.0/gtk.css" ] && cp -a "$HOME/.config/gtk-3.0/gtk.css" "$BACKUP_DIR/gtk.css"
[ -f "$HOME/.config/autostart/picom-liquid-glass.desktop" ] && cp -a "$HOME/.config/autostart/picom-liquid-glass.desktop" "$BACKUP_DIR/picom-liquid-glass.desktop"
ln -sfn "$BACKUP_DIR" "$HOME/.config/liquid-glass-backup/latest"

echo "[2/7] Menginstal paket yang diperlukan (picom, git, theme engines)..."
if ! find /var/lib/apt/lists -maxdepth 1 -type f -mmin -60 2>/dev/null | grep -q .; then
  sudo apt-get update
else
  echo "  -> Cache apt masih segar (< 60 menit), melewati apt-get update."
fi

CANDIDATE_PKGS=(picom git psmisc sassc libglib2.0-dev-bin gtk2-engines-murrine gtk2-engines-pixbuf)
if [ "$WITH_DOCK" -eq 1 ]; then
  CANDIDATE_PKGS+=(plank)
fi

INSTALL_PKGS=()
SKIPPED_PKGS=()
for pkg in "${CANDIDATE_PKGS[@]}"; do
  cand="$(apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2}')"
  if [ -n "$cand" ] && [ "$cand" != "(none)" ]; then
    INSTALL_PKGS+=("$pkg")
  else
    SKIPPED_PKGS+=("$pkg")
  fi
done

if [ "${#SKIPPED_PKGS[@]}" -gt 0 ]; then
  echo "  -> Melewati paket yang tidak tersedia di repo Kali saat ini (tidak wajib untuk GTK3/GTK4): ${SKIPPED_PKGS[*]}"
fi

if [ "${#INSTALL_PKGS[@]}" -gt 0 ]; then
  sudo apt-get install -y "${INSTALL_PKGS[@]}"
fi

if ! command -v picom >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  echo "ERROR: Paket wajib 'picom' atau 'git' belum terpasang."
  exit 1
fi

echo "[3/7] Mengunduh & memasang tema Liquid Glass ($MODE)..."
THEME_NAME=""
ICON_NAME=""

install_theme_repo() {
  local repo_url="$1"
  local dir_name="$2"
  local color_flag="$3"

  if [ -d "$WORK_DIR/$dir_name/.git" ]; then
    git -C "$WORK_DIR/$dir_name" pull --ff-only || true
  else
    git clone --depth=1 "$repo_url" "$WORK_DIR/$dir_name"
  fi
  (cd "$WORK_DIR/$dir_name" && ./install.sh -d "$HOME/.themes" -c "$color_flag" -o normal)
}

install_icon_repo() {
  local repo_url="$1"
  local dir_name="$2"

  if [ -d "$WORK_DIR/$dir_name/.git" ]; then
    git -C "$WORK_DIR/$dir_name" pull --ff-only || true
  else
    git clone --depth=1 "$repo_url" "$WORK_DIR/$dir_name"
  fi
  (cd "$WORK_DIR/$dir_name" && ./install.sh -d "$HOME/.local/share/icons")
}

# Primary: MacTahoe (macOS Tahoe Liquid Glass style); Fallback: WhiteSur
if install_theme_repo "https://github.com/vinceliuice/MacTahoe-gtk-theme.git" "MacTahoe-gtk-theme" "$MODE"; then
  if [ "$MODE" = "dark" ]; then
    THEME_NAME="$(find "$HOME/.themes" -maxdepth 1 -type d -name 'MacTahoe-Dark*' | sort | head -n1 | xargs -r basename)"
  else
    THEME_NAME="$(find "$HOME/.themes" -maxdepth 1 -type d -name 'MacTahoe-Light*' | sort | head -n1 | xargs -r basename)"
  fi
fi

if [ -z "$THEME_NAME" ]; then
  echo "Fallback ke WhiteSur-gtk-theme..."
  install_theme_repo "https://github.com/vinceliuice/WhiteSur-gtk-theme.git" "WhiteSur-gtk-theme" "$MODE"
  if [ "$MODE" = "dark" ]; then
    THEME_NAME="$(find "$HOME/.themes" -maxdepth 1 -type d -name 'WhiteSur-Dark*' | sort | head -n1 | xargs -r basename)"
  else
    THEME_NAME="$(find "$HOME/.themes" -maxdepth 1 -type d -name 'WhiteSur-Light*' | sort | head -n1 | xargs -r basename)"
  fi
fi

if install_icon_repo "https://github.com/vinceliuice/MacTahoe-icon-theme.git" "MacTahoe-icon-theme"; then
  if [ "$MODE" = "dark" ]; then
    ICON_NAME="$(find "$HOME/.local/share/icons" -maxdepth 1 -type d -iname 'MacTahoe*dark*' | sort | head -n1 | xargs -r basename)"
  fi
  [ -z "$ICON_NAME" ] && ICON_NAME="$(find "$HOME/.local/share/icons" -maxdepth 1 -type d -iname 'MacTahoe*' | sort | head -n1 | xargs -r basename)"
else
  echo "Fallback ke WhiteSur-icon-theme..."
  install_icon_repo "https://github.com/vinceliuice/WhiteSur-icon-theme.git" "WhiteSur-icon-theme" || true
  if [ "$MODE" = "dark" ]; then
    ICON_NAME="$(find "$HOME/.local/share/icons" -maxdepth 1 -type d -iname 'WhiteSur*dark*' | sort | head -n1 | xargs -r basename)"
  fi
  [ -z "$ICON_NAME" ] && ICON_NAME="$(find "$HOME/.local/share/icons" -maxdepth 1 -type d -iname 'WhiteSur*' | sort | head -n1 | xargs -r basename)"
fi

echo "  -> GTK/WM Theme: ${THEME_NAME:-tidak berubah}"
echo "  -> Icon Theme:   ${ICON_NAME:-tidak berubah}"

echo "[4/7] Menulis konfigurasi Picom (dual_kawase blur + rounded corners)..."
cat > "$HOME/.config/picom/picom.conf" <<'EOF'
#################################
#            Backend            #
#################################
backend = "glx";
vsync = true;
glx-no-stencil = true;
glx-no-rebind-pixmap = true;
use-damage = true;

#################################
#       Rounded Corners         #
#################################
corner-radius = 16;
rounded-corners-exclude = [
  "window_type = 'desktop'",
  "window_type = 'tooltip'",
  "class_g = 'Plank'"
];

#################################
#     Liquid Glass Blur         #
#################################
blur-method = "dual_kawase";
blur-strength = 8;
blur-background = true;
blur-background-frame = true;
blur-background-fixed = true;
blur-background-exclude = [
  "window_type = 'desktop'",
  "class_g = 'slop'",
  "class_g = 'Plank'",
  "_GTK_FRAME_EXTENTS@:c"
];

#################################
#         Transparency          #
#################################
inactive-opacity = 0.88;
active-opacity = 0.96;
frame-opacity = 0.82;
inactive-opacity-override = false;

opacity-rule = [
  "100:class_g = 'Firefox'",
  "100:class_g = 'firefox'",
  "100:class_g = 'firefox-esr'",
  "100:class_g = 'Google-chrome'",
  "100:class_g = 'Chromium'",
  "100:class_g = 'mpv'",
  "100:class_g = 'vlc'",
  "88:class_g = 'Thunar'",
  "86:class_g = 'Xfce4-terminal'",
  "90:class_g = 'Xfce4-panel'",
  "92:class_g = 'Xfce4-appfinder'",
  "92:window_type = 'popup_menu'",
  "92:window_type = 'dropdown_menu'"
];

#################################
#           Shadows             #
#################################
shadow = true;
shadow-radius = 22;
shadow-opacity = 0.42;
shadow-offset-x = -18;
shadow-offset-y = -14;
shadow-exclude = [
  "name = 'Notification'",
  "class_g = 'Conky'",
  "class_g ?= 'Notify-osd'",
  "class_g = 'Cairo-clock'",
  "class_g = 'Plank'",
  "_GTK_FRAME_EXTENTS@:c"
];

#################################
#            Fading             #
#################################
fading = true;
fade-in-step = 0.04;
fade-out-step = 0.04;
fade-delta = 5;

detect-rounded-corners = true;
detect-client-opacity = true;
detect-transient = true;
mark-wmwin-focused = true;
mark-ovredir-focused = true;

wintypes:
{
  tooltip = { fade = true; shadow = true; opacity = 0.90; focus = true; full-shadow = false; };
  dock = { shadow = true; clip-shadow-above = true; };
  dnd = { shadow = false; };
  popup_menu = { opacity = 0.92; shadow = true; };
  dropdown_menu = { opacity = 0.92; shadow = true; };
  menu = { opacity = 0.92; shadow = true; };
};
EOF

echo "[5/7] Menambahkan styling Liquid Glass ke ~/.config/gtk-3.0/gtk.css..."
GTK_CSS="$HOME/.config/gtk-3.0/gtk.css"
touch "$GTK_CSS"

# Remove previous Liquid Glass block if re-running
python3 - "$GTK_CSS" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()
text = re.sub(r'/\* BEGIN LIQUID GLASS \*/.*?/\* END LIQUID GLASS \*/\n?', '', text, flags=re.S)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
PY

if [ "$MODE" = "dark" ]; then
  PANEL_BG="rgba(20, 24, 34, 0.42)"
  PANEL_BORDER="rgba(255, 255, 255, 0.22)"
  MENU_BG="rgba(24, 28, 40, 0.62)"
  THUNAR_BG="rgba(22, 26, 36, 0.36)"
  THUNAR_VIEW_BG="rgba(16, 20, 30, 0.22)"
  FG_HIGHLIGHT="rgba(255, 255, 255, 0.26)"
else
  PANEL_BG="rgba(245, 248, 255, 0.48)"
  PANEL_BORDER="rgba(255, 255, 255, 0.72)"
  MENU_BG="rgba(248, 250, 255, 0.68)"
  THUNAR_BG="rgba(240, 245, 255, 0.42)"
  THUNAR_VIEW_BG="rgba(255, 255, 255, 0.30)"
  FG_HIGHLIGHT="rgba(255, 255, 255, 0.80)"
fi

cat >> "$GTK_CSS" <<EOF
/* BEGIN LIQUID GLASS */
window-frame, .window-frame:backdrop, decoration {
  box-shadow: none;
  border-style: none;
  margin: 0px;
  border-radius: 16px;
}

.xfce4-panel {
  border-radius: 14px;
  margin: 5px 8px;
  padding: 2px 6px;
  background-color: ${PANEL_BG};
  border: 1px solid ${PANEL_BORDER};
  box-shadow: inset 0 1px 0 ${FG_HIGHLIGHT}, 0 8px 24px rgba(0, 0, 0, 0.22);
}

.xfce4-panel button {
  border-radius: 10px;
}

menu, .menu, .context-menu, .popover, .popover.background {
  background-color: ${MENU_BG};
  border-radius: 14px;
  border: 1px solid ${PANEL_BORDER};
  box-shadow: inset 0 1px 0 ${FG_HIGHLIGHT};
}

.thunar, .thunar menubar, .thunar toolbar, .thunar .sidebar {
  background-color: ${THUNAR_BG};
  border: none;
}

.thunar treeview, .thunar scrolledwindow, .thunar iconview {
  background-color: ${THUNAR_VIEW_BG};
  border: none;
}
/* END LIQUID GLASS */
EOF

echo "[6/7] Menerapkan tema XFCE & transparansi terminal..."
if [ -n "$THEME_NAME" ]; then
  xfconf-query -c xsettings -p /Net/ThemeName -s "$THEME_NAME" || true
  if [ -d "$HOME/.themes/$THEME_NAME/xfwm4" ]; then
    xfconf-query -c xfwm4 -p /general/theme -s "$THEME_NAME" || true
  fi
fi

if [ -n "$ICON_NAME" ]; then
  xfconf-query -c xsettings -p /Net/IconThemeName -s "$ICON_NAME" || true
fi

# Enable slight transparency in xfce4-terminal so blur shows through
xfconf-query -c xfce4-terminal -p /background-mode -n -t string -s "TERMINAL_BACKGROUND_TRANSPARENT" 2>/dev/null || \
  xfconf-query -c xfce4-terminal -p /background-mode -s "TERMINAL_BACKGROUND_TRANSPARENT" || true
xfconf-query -c xfce4-terminal -p /background-darkness -n -t double -s 0.72 2>/dev/null || \
  xfconf-query -c xfce4-terminal -p /background-darkness -s 0.72 || true

# Disable built-in XFCE compositor so Picom takes over cleanly
xfconf-query -c xfwm4 -p /general/use_compositing -s false || true

echo "[7/7] Mengaktifkan Picom & autostart..."
cat > "$HOME/.config/autostart/picom-liquid-glass.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Picom Liquid Glass
Comment=X11 Compositor with dual_kawase blur and rounded corners
Exec=picom --config $HOME/.config/picom/picom.conf -b
Terminal=false
Hidden=false
X-GNOME-Autostart-enabled=true
EOF

if [ "$WITH_DOCK" -eq 1 ]; then
  cat > "$HOME/.config/autostart/plank-dock.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Plank Dock
Comment=Floating macOS-style dock
Exec=plank
Terminal=false
Hidden=false
X-GNOME-Autostart-enabled=true
EOF
fi

killall picom 2>/dev/null || true
sleep 0.5
if ! picom --config "$HOME/.config/picom/picom.conf" -b; then
  echo "PERINGATAN: Picom gagal jalan dengan backend GLX (mungkin GPU/VM tidak mendukung GLX)."
  echo "Coba edit ~/.config/picom/picom.conf -> ubah 'backend = \"glx\";' menjadi 'backend = \"xrender\";' lalu jalankan:"
  echo "  picom --config ~/.config/picom/picom.conf -b"
fi

# Reload XFCE panel to apply floating glass CSS
xfce4-panel -r >/dev/null 2>&1 || true

if [ "$WITH_DOCK" -eq 1 ]; then
  nohup plank >/dev/null 2>&1 &
fi

cat <<EOF

Selesai! Tampilan Liquid Glass ($MODE) sudah diterapkan.
Catatan:
- Jika efek blur belum terasa di VM, cek 'backend' di ~/.config/picom/picom.conf.
- Untuk wallpaper yang paling bagus dengan Liquid Glass, gunakan wallpaper abstrak/gradient berwarna kontras tinggi.
- Untuk mengembalikan tampilan semula kapan saja, jalankan:
    bash "$(cd "$(dirname "$0")" && pwd)/restore-default.sh"
EOF
