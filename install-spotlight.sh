#!/usr/bin/env bash
set -euo pipefail

# macOS Spotlight-style Search (Rofi + Liquid Glass) for Kali Linux XFCE + X11

MODE="dark"
SHORTCUT="<Super>space"
SHORTCUT_LABEL="Super + Space (tombol Windows + Spasi)"

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --alt-space)
      SHORTCUT="<Alt>space"
      SHORTCUT_LABEL="Alt + Space"
      ;;
    --super-space)
      SHORTCUT="<Super>space"
      SHORTCUT_LABEL="Super + Space (tombol Windows + Spasi)"
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-spotlight.sh [OPTIONS]

Options:
  --dark         Tema Dark Liquid Glass Spotlight (default)
  --light        Tema Light Liquid Glass Spotlight
  --super-space  Shortcut Super + Space / tombol Windows + Spasi (default)
  --alt-space    Shortcut Alt + Space (alternatif jika Superbentrok)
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

if ! command -v apt-get >/dev/null 2>&1 || ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE)."
  exit 1
fi

echo "[1/5] Memasang Rofi (dan rofi-calc jika tersedia)..."
if ! find /var/lib/apt/lists -maxdepth 1 -type f -mmin -60 2>/dev/null | grep -q .; then
  sudo apt-get update
fi

INSTALL_PKGS=(rofi)
CALC_CAND="$(apt-cache policy rofi-calc 2>/dev/null | awk '/Candidate:/ {print $2}')"
if [ -n "$CALC_CAND" ] && [ "$CALC_CAND" != "(none)" ]; then
  INSTALL_PKGS+=(rofi-calc)
fi
sudo apt-get install -y "${INSTALL_PKGS[@]}"

mkdir -p "$HOME/.config/rofi" "$HOME/.local/bin"

echo "[2/5] Membuat tema Liquid Glass Spotlight ($MODE) di ~/.config/rofi/spotlight-glass.rasi..."
if [ "$MODE" = "dark" ]; then
  BG_GLASS="rgba(20, 24, 36, 62%)"
  BG_INPUT="rgba(255, 255, 255, 9%)"
  BG_SEL="rgba(255, 255, 255, 18%)"
  BORDER_GLASS="rgba(255, 255, 255, 24%)"
  FG_MAIN="rgba(245, 247, 255, 96%)"
  FG_DIM="rgba(220, 226, 240, 58%)"
  ACCENT="rgba(120, 185, 255, 100%)"
else
  BG_GLASS="rgba(246, 249, 255, 68%)"
  BG_INPUT="rgba(255, 255, 255, 58%)"
  BG_SEL="rgba(0, 110, 255, 18%)"
  BORDER_GLASS="rgba(255, 255, 255, 78%)"
  FG_MAIN="rgba(20, 24, 34, 96%)"
  FG_DIM="rgba(40, 48, 66, 56%)"
  ACCENT="rgba(0, 110, 255, 100%)"
fi

cat > "$HOME/.config/rofi/spotlight-glass.rasi" <<EOF
configuration {
    show-icons:          true;
    display-drun:        "Apps";
    display-run:         "Cmd";
    display-window:      "Win";
    display-filebrowser: "Files";
    display-combi:       "Search";
    display-calc:        "Calc";
    drun-display-format: "{name}";
    disable-history:     false;
    sort:                true;
    sorting-method:      "fzf";
    case-sensitive:      false;
    combi-hide-mode-prefix: false;
    kb-mode-next:        "Shift+Right,Control+Tab";
    kb-mode-previous:    "Shift+Left,Control+ISO_Left_Tab";
}

* {
    bg-glass:     ${BG_GLASS};
    bg-input:     ${BG_INPUT};
    bg-sel:       ${BG_SEL};
    border-glass: ${BORDER_GLASS};
    fg-main:      ${FG_MAIN};
    fg-dim:       ${FG_DIM};
    accent:       ${ACCENT};

    background-color: transparent;
    text-color:       @fg-main;
    font:             "Sans 12";
}

window {
    transparency:     "real";
    location:         center;
    anchor:           center;
    y-offset:         -110px;
    width:            640px;
    border-radius:    20px;
    border:           1px solid;
    border-color:     @border-glass;
    background-color: @bg-glass;
    padding:          14px;
}

mainbox {
    spacing:  10px;
    children: [ inputbar, listview, mode-switcher ];
}

inputbar {
    background-color: @bg-input;
    border:           1px solid;
    border-color:     @border-glass;
    border-radius:    14px;
    padding:          12px 16px;
    spacing:          12px;
    children:         [ prompt, entry ];
}

prompt {
    text-color:     @accent;
    vertical-align: 0.5;
    font:           "Sans Bold 12";
}

entry {
    text-color:        @fg-main;
    placeholder:       "Cari aplikasi, file, perintah...";
    placeholder-color: @fg-dim;
    vertical-align:    0.5;
    font:              "Sans 13";
}

listview {
    columns:       1;
    lines:         7;
    dynamic:       true;
    cycle:         true;
    scrollbar:     false;
    fixed-height:  false;
    spacing:       4px;
    margin:        2px 0px 0px 0px;
}

element {
    orientation:   horizontal;
    spacing:       12px;
    padding:       9px 12px;
    border-radius: 12px;
    cursor:        pointer;
}

element selected.normal,
element selected.active {
    background-color: @bg-sel;
    border:           1px solid;
    border-color:     @border-glass;
}

element-icon {
    size:           26px;
    vertical-align: 0.5;
}

element-text {
    vertical-align: 0.5;
    text-color:     @fg-main;
    highlight:      bold underline;
}

mode-switcher {
    spacing: 8px;
    margin:  4px 0px 0px 0px;
}

button {
    padding:       5px 10px;
    border-radius: 10px;
    text-color:    @fg-dim;
    font:          "Sans 9";
}

button selected {
    background-color: @bg-sel;
    text-color:       @fg-main;
}
EOF

echo "[3/5] Membuat launcher helper ~/.local/bin/spotlight-glass..."
HAS_CALC=0
if dpkg -s rofi-calc >/dev/null 2>&1; then
  HAS_CALC=1
fi

cat > "$HOME/.local/bin/spotlight-glass" <<EOF
#!/usr/bin/env bash
# Toggle macOS Spotlight-style Rofi launcher
if pkill -x rofi >/dev/null 2>&1; then
  exit 0
fi

THEME="\$HOME/.config/rofi/spotlight-glass.rasi"
MODES="combi,drun,filebrowser,window,run"
COMBI="drun,window,run"
if [ "${HAS_CALC}" -eq 1 ]; then
  MODES="combi,drun,filebrowser,window,run,calc"
fi

if rofi -help 2>&1 | grep -q -- '-modes'; then
  exec rofi -show combi -combi-modes "\$COMBI" -modes "\$MODES" -theme "\$THEME"
else
  exec rofi -show combi -combi-modi "\$COMBI" -modi "\$MODES" -theme "\$THEME"
fi
EOF
chmod +x "$HOME/.local/bin/spotlight-glass"

echo "[4/5] Menjaga teks Rofi tetap tajam di Picom (opacity 100% hanya pada window Rofi)..."
PICOM_CONF="$HOME/.config/picom/picom.conf"
if [ -f "$PICOM_CONF" ] && ! grep -q "class_g = 'Rofi'" "$PICOM_CONF"; then
  python3 - "$PICOM_CONF" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()
if 'opacity-rule = [' in text:
    text = re.sub(
        r'(opacity-rule\s*=\s*\[\n)',
        '\\1  "100:class_g = \'Rofi\'",\n',
        text,
        count=1,
    )
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
PY
  if pgrep -x picom >/dev/null 2>&1; then
    killall picom 2>/dev/null || true
    sleep 0.3
    picom --config "$PICOM_CONF" -b >/dev/null 2>&1 || true
  fi
fi

echo "[5/5] Mengatur shortcut keyboard $SHORTCUT_LABEL..."
# Backup existing binding if any
OLD_CMD="$(xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$SHORTCUT" 2>/dev/null || true)"
mkdir -p "$HOME/.config/liquid-glass-backup"
{
  printf 'SHORTCUT=%q\n' "$SHORTCUT"
  printf 'OLD_CMD=%q\n' "$OLD_CMD"
} > "$HOME/.config/liquid-glass-backup/spotlight-shortcut.env"

xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$SHORTCUT" -n -t string -s "$HOME/.local/bin/spotlight-glass" 2>/dev/null || \
  xfconf-query -c xfce4-keyboard-shortcuts -p "/commands/custom/$SHORTCUT" -s "$HOME/.local/bin/spotlight-glass"

cat <<EOF

Selesai! Spotlight Liquid Glass sudah siap.
Tekan: $SHORTCUT_LABEL

Tips pemakaian:
- Ketik langsung untuk mencari aplikasi, jendela yang sedang terbuka, atau perintah.
- Tekan Ctrl+Tab atau Shift+Panah Kiri/Kanan untuk pindah tab: Search / Apps / Files / Win / Cmd.
- Tekan $SHORTCUT_LABEL lagi (atau Esc) untuk menutup.
- Jika tombol Super+Space bentrok dengan menu Whisker/lainnya, jalankan ulang dengan --alt-space.
- Untuk menghapus Spotlight kapan saja:
    bash "$(cd "$(dirname "$0")" && pwd)/remove-spotlight.sh"
EOF
