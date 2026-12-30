#!/usr/bin/env bash
set -euo pipefail

# Style Kali Linux Terminal (QTerminal & xfce4-terminal) to match Liquid Glass
# Fix: Uses built-in Kali-Dark (or Kali-Light) so QTerminal NEVER falls back to white!
# Also keeps original qterminal.ini intact via targeted line edits (no configparser rewrite).

MODE="dark"
TRANSP=38   # 0 = solid, 100 = fully transparent (30-45 is sweet spot for Liquid Glass)

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --transp=*) TRANSP="${arg#*=}" ;;
    -h|--help)
      cat <<'EOF'
Usage: ./style-terminal.sh [OPTIONS]

Options:
  --dark         Mode gelap Liquid Glass (default, pakai Kali-Dark)
  --light        Mode terang Liquid Glass
  --transp=NUM   Persen transparansi background terminal 0-100 (default: 38)
  -h, --help     Tampilkan bantuan ini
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
mkdir -p "$BACKUP_DIR"

echo "[1/3] Menyesuaikan rule Picom (opacity 100% agar teks tajam, blur tetap jalan)..."
PICOM_CONF="$HOME/.config/picom/picom.conf"
if [ -f "$PICOM_CONF" ]; then
  python3 - "$PICOM_CONF" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()

text = re.sub(r'^\s*"\d+:class_g = \'Xfce4-terminal\'",?\n', '', text, flags=re.M)
text = re.sub(r'^\s*"\d+:class_g = \'qterminal\'",?\n', '', text, flags=re.M)
text = re.sub(r'^\s*"\d+:class_g = \'QTerminal\'",?\n', '', text, flags=re.M)

if 'opacity-rule = [' in text:
    insert = (
        '  "100:class_g = \'qterminal\'",\n'
        '  "100:class_g = \'QTerminal\'",\n'
        '  "100:class_g = \'Xfce4-terminal\'",\n'
    )
    text = re.sub(r'(opacity-rule\s*=\s*\[\n)', r'\1' + insert, text, count=1)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
PY
  killall picom 2>/dev/null || true
  sleep 0.3
  picom --config "$PICOM_CONF" -b >/dev/null 2>&1 || true
fi

# 2. QTerminal (default Kali Linux terminal)
QTERM_INI="$HOME/.config/qterminal.org/qterminal.ini"
if command -v qterminal >/dev/null 2>&1 || [ -f "$QTERM_INI" ]; then
  echo "[2/3] Memperbaiki & mengatur QTerminal (mode: $MODE, transparansi: ${TRANSP}%)..."

  # Pick a GUARANTEED existing built-in scheme so qtermwidget never falls back to white!
  SCHEME=""
  if [ "$MODE" = "dark" ]; then
    CANDS=("Kali-Dark" "DarkPastels" "SolarizedDark" "GreenOnBlack" "WhiteOnBlack" "BreezeModified")
  else
    CANDS=("Kali-Light" "SolarizedLight" "WhiteOnBlack")
  fi

  for name in "${CANDS[@]}"; do
    if [ -f "/usr/share/qtermwidget6/color-schemes/${name}.colorscheme" ] || \
       [ -f "/usr/share/qtermwidget5/color-schemes/${name}.colorscheme" ]; then
      SCHEME="$name"
      break
    fi
  done

  if [ -z "$SCHEME" ]; then
    # Fall back to the first dark-ish scheme installed, or restore backup
    SCHEME="$(ls /usr/share/qtermwidget6/color-schemes/*.colorscheme /usr/share/qtermwidget5/color-schemes/*.colorscheme 2>/dev/null | head -n1 | xargs -r basename | sed 's/\.colorscheme$//' || true)"
  fi
  echo "  -> ColorScheme yang dipakai: ${SCHEME:-default}"

  # Remove our earlier LiquidGlass custom scheme from wrong paths to keep things clean
  rm -f "$HOME/.local/share/qtermwidget5/color-schemes/LiquidGlassDark.colorscheme" \
        "$HOME/.local/share/qtermwidget5/color-schemes/LiquidGlassLight.colorscheme" \
        "$HOME/.local/share/qtermwidget6/color-schemes/LiquidGlassDark.colorscheme" \
        "$HOME/.local/share/qtermwidget6/color-schemes/LiquidGlassLight.colorscheme"

  # Restore original backup first if it exists, then apply clean targeted edits
  if [ -f "$BACKUP_DIR/qterminal.ini.bak" ]; then
    cp -a "$BACKUP_DIR/qterminal.ini.bak" "$QTERM_INI"
  fi
  mkdir -p "$(dirname "$QTERM_INI")"
  touch "$QTERM_INI"

  python3 - "$QTERM_INI" "$TRANSP" "$SCHEME" <<'PY'
import re, sys

path, transp, scheme = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()

def set_ini_key(content, section, key, value, alt_keys=()):
    # Ensure section exists
    sec_re = re.compile(rf'(^\[{re.escape(section)}\]\s*$)', re.M)
    if not sec_re.search(content):
        if content and not content.endswith('\n'):
            content += '\n'
        content += f'\n[{section}]\n{key}={value}\n'
        return content

    # Split into section body
    lines = content.splitlines(keepends=True)
    out = []
    in_sec = False
    replaced = False
    target_keys = {key.lower()} | {k.lower() for k in alt_keys}

    for line in lines:
        stripped = line.strip()
        if stripped.startswith('[') and stripped.endswith(']'):
            if in_sec and not replaced:
                out.append(f'{key}={value}\n')
                replaced = True
            in_sec = (stripped == f'[{section}]')
            out.append(line)
            continue

        if in_sec and '=' in line and not stripped.startswith(('#', ';')):
            k = line.split('=', 1)[0].strip()
            if k.lower() in target_keys:
                if not replaced:
                    out.append(f'{k}={value}\n')
                    replaced = True
                continue  # skip duplicate alt keys
        out.append(line)

    if in_sec and not replaced:
        if out and not out[-1].endswith('\n'):
            out[-1] += '\n'
        out.append(f'{key}={value}\n')
    return ''.join(out)

text = set_ini_key(text, 'General', 'TerminalTransparency', transp)
text = set_ini_key(text, 'General', 'TerminalMargin', '10')
text = set_ini_key(text, 'MainWindow', 'ApplicationTransparency', '8')
if scheme:
    text = set_ini_key(text, 'General', 'colorScheme', scheme, alt_keys=('ColorScheme',))

with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
PY
fi

# 3. xfce4-terminal (if installed)
if command -v xfce4-terminal >/dev/null 2>&1 && command -v xfconf-query >/dev/null 2>&1; then
  echo "[3/3] Mengatur xfce4-terminal..."
  DARKNESS="$(python3 -c "print(round(max(0.05, 1.0 - ${TRANSP}/100.0), 2))")"
  xfconf_set() {
    local prop="$1" typ="$2" val="$3"
    xfconf-query -c xfce4-terminal -p "$prop" -s "$val" 2>/dev/null || \
      xfconf-query -c xfce4-terminal -p "$prop" -n -t "$typ" -s "$val" || true
  }
  xfconf_set /background-mode string "TERMINAL_BACKGROUND_TRANSPARENT"
  xfconf_set /background-darkness double "$DARKNESS"
  if [ "$MODE" = "dark" ]; then
    xfconf_set /color-background string "#121622"
    xfconf_set /color-foreground string "#f0f4ff"
  else
    xfconf_set /color-background string "#f5f8ff"
    xfconf_set /color-foreground string "#181c28"
  fi
fi

cat <<EOF

Selesai! QTerminal sekarang memakai skema bawaan Kali (${SCHEME:-default}) + transparansi ${TRANSP}%.

PENTING:
1. Tutup SEMUA jendela QTerminal lalu buka jendela baru (supaya setting tidak tertimpa saat ditutup).
   Cara paling aman supaya langsung aktif tanpa tertimpa:
     killall qterminal
   (lalu buka QTerminal lagi dari dock/Spotlight!).
2. Cek juga di dalam QTerminal:
   File -> Preferences -> Appearance -> Color scheme: pilih "Kali-Dark", Terminal transparency: ${TRANSP}%.
3. Kalau background masih solid (belum blur), pastikan Picom jalan:
     pgrep -a picom
EOF
