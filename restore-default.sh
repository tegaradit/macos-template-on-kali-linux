#!/usr/bin/env bash
set -euo pipefail

# Restore original XFCE settings & remove Liquid Glass extras

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE)."
  exit 1
fi

BACKUP_DIR="$HOME/.config/liquid-glass-backup/latest"

echo "[1/5] Menghentikan Picom, Plank, Cairo-Dock & menghapus autostart..."
killall picom plank cairo-dock 2>/dev/null || true
rm -f "$HOME/.config/autostart/picom-liquid-glass.desktop" \
      "$HOME/.config/autostart/plank-dock.desktop" \
      "$HOME/.config/autostart/cairo-dock.desktop"

echo "[2/5] Menghapus Spotlight, Dynamic Island & Window Tiler..."
if [ -f "$SCRIPT_DIR/remove-spotlight.sh" ]; then
  bash "$SCRIPT_DIR/remove-spotlight.sh" || true
fi
if [ -f "$SCRIPT_DIR/install-dynamic-island.sh" ]; then
  bash "$SCRIPT_DIR/install-dynamic-island.sh" --restore || true
fi
rm -f "$HOME/.local/bin/liquid-tile" "$HOME/.local/bin/liquid-tile-picker"
for key in "<Super>z" "<Alt>z" "<Super>Left" "<Super>Right" "<Super>Up" "<Super>Down"; do
  xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$key" -r 2>/dev/null || true
done

echo "[3/5] Mengembalikan prompt shell Kali..."
if [ -f "$SCRIPT_DIR/style-prompt-mac.sh" ]; then
  bash "$SCRIPT_DIR/style-prompt-mac.sh" --restore || true
fi

echo "[4/5] Mengembalikan konfigurasi tema, compositor & terminal XFCE..."
if [ -d "$BACKUP_DIR" ]; then
  # shellcheck source=/dev/null
  source "$BACKUP_DIR/xfconf.env"

  [ -n "${GTK_THEME:-}" ] && xfconf-query -c xsettings -p /Net/ThemeName -s "$GTK_THEME" || true
  [ -n "${ICON_THEME:-}" ] && xfconf-query -c xsettings -p /Net/IconThemeName -s "$ICON_THEME" || true
  [ -n "${WM_THEME:-}" ] && xfconf-query -c xfwm4 -p /general/theme -s "$WM_THEME" || true
  [ -n "${USE_COMPOSITING:-}" ] && xfconf-query -c xfwm4 -p /general/use_compositing -s "$USE_COMPOSITING" || xfconf-query -c xfwm4 -p /general/use_compositing -s true

  if [ -n "${TERM_BG_MODE:-}" ]; then
    xfconf-query -c xfce4-terminal -p /background-mode -s "$TERM_BG_MODE" || true
  else
    xfconf-query -c xfce4-terminal -p /background-mode -s "TERMINAL_BACKGROUND_SOLID" || true
  fi
  if [ -n "${TERM_BG_DARK:-}" ]; then
    xfconf-query -c xfce4-terminal -p /background-darkness -s "$TERM_BG_DARK" || true
  fi

  if [ -f "$BACKUP_DIR/picom.conf" ]; then
    cp -a "$BACKUP_DIR/picom.conf" "$HOME/.config/picom/picom.conf"
  else
    rm -f "$HOME/.config/picom/picom.conf"
  fi

  if [ -f "$BACKUP_DIR/gtk.css" ]; then
    cp -a "$BACKUP_DIR/gtk.css" "$HOME/.config/gtk-3.0/gtk.css"
  fi
else
  echo "Backup utama tidak ditemukan; mengembalikan compositor XFCE & menghapus blok CSS Liquid Glass."
  xfconf-query -c xfwm4 -p /general/use_compositing -s true || true
fi

if [ -f "$HOME/.config/liquid-glass-backup/qterminal.ini.bak" ]; then
  cp -a "$HOME/.config/liquid-glass-backup/qterminal.ini.bak" "$HOME/.config/qterminal.org/qterminal.ini"
fi

if [ -f "$HOME/.config/gtk-3.0/gtk.css" ]; then
  python3 - "$HOME/.config/gtk-3.0/gtk.css" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()
text = re.sub(r'/\* BEGIN LIQUID GLASS \*/.*?/\* END LIQUID GLASS \*/\n?', '', text, flags=re.S)
text = re.sub(r'/\* BEGIN LIQUID GLASS DOCK \*/.*?/\* END LIQUID GLASS DOCK \*/\n?', '', text, flags=re.S)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
PY
fi

echo "[5/5] Memuat ulang panel XFCE..."
xfce4-panel -r >/dev/null 2>&1 || true

cat <<'EOF'

Selesai! Pengaturan Liquid Glass telah dibersihkan.
Jalankan 'exec zsh' untuk mengembalikan prompt terminal Kali.
(Jika posisi/isi panel atas ingin dikembalikan juga, file backup panel tersimpan di ~/.config/liquid-glass-backup/.)
EOF
