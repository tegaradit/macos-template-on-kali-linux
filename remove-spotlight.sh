#!/usr/bin/env bash
set -euo pipefail

# Remove Liquid Glass Spotlight launcher & restore previous shortcut

if ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE)."
  exit 1
fi

SHORTCUT_ENV="$HOME/.config/liquid-glass-backup/spotlight-shortcut.env"
if [ -f "$SHORTCUT_ENV" ]; then
  # shellcheck source=/dev/null
  source "$SHORTCUT_ENV"
  if [ -n "${SHORTCUT:-}" ]; then
    if [ -n "${OLD_CMD:-}" ]; then
      xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$SHORTCUT" -s "$OLD_CMD" || true
    else
      xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$SHORTCUT" -r || true
    fi
  fi
  rm -f "$SHORTCUT_ENV"
fi

rm -f "$HOME/.local/bin/spotlight-glass" "$HOME/.config/rofi/spotlight-glass.rasi"
echo "Selesai! Spotlight Liquid Glass telah dihapus dan shortcut dikembalikan."
