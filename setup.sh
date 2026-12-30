#!/usr/bin/env bash
set -euo pipefail

# One-command installer: Kali Linux / Debian XFCE -> macOS Liquid Glass setup
# Runs every modular script in the optimal order (safe & reversible).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MODE="dark"
SHORTCUT_FLAG="--super-space"
TOPBAR_SIZE=38
TOPBAR_ICON_SIZE=22
RADIUS=12
TRANSP=38
KEEP_AUDIO=0
WITH_USER=0
PREFER_CAIRO=0
SKIP_DOCK=0
SKIP_SPOTLIGHT=0
SKIP_TILER=0
SKIP_ISLAND=0
SKIP_TERMINAL=0
SKIP_PROMPT=0
DO_RESTORE=0

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --alt-space) SHORTCUT_FLAG="--alt-space" ;;
    --super-space) SHORTCUT_FLAG="--super-space" ;;
    --topbar-size=*) TOPBAR_SIZE="${arg#*=}" ;;
    --topbar-icon-size=*) TOPBAR_ICON_SIZE="${arg#*=}" ;;
    --radius=*) RADIUS="${arg#*=}" ;;
    --transp=*) TRANSP="${arg#*=}" ;;
    --keep-audio) KEEP_AUDIO=1 ;;
    --with-user) WITH_USER=1 ;;
    --cairo) PREFER_CAIRO=1 ;;
    --skip-dock) SKIP_DOCK=1 ;;
    --skip-spotlight) SKIP_SPOTLIGHT=1 ;;
    --skip-tiler) SKIP_TILER=1 ;;
    --skip-island) SKIP_ISLAND=1 ;;
    --skip-terminal) SKIP_TERMINAL=1 ;;
    --skip-prompt) SKIP_PROMPT=1 ;;
    --restore) DO_RESTORE=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./setup.sh [OPTIONS]

Pasang seluruh tampilan macOS Liquid Glass di Kali Linux / Debian (XFCE + X11)
dalam satu perintah.

Options:
  --dark                 Tema gelap Liquid Glass (default)
  --light                Tema terang Liquid Glass
  --super-space          Shortcut Spotlight Super+Space (default)
  --alt-space            Shortcut Spotlight Alt+Space
  --topbar-size=PX       Tinggi panel atas dalam px (default: 38)
  --topbar-icon-size=PX  Ukuran ikon panel atas dalam px (default: 22)
  --keep-audio           Tetap tampilkan ikon suara di panel atas
  --radius=PX            Radius sudut jendela Picom (default: 12)
  --transp=NUM           Transparansi background terminal 0-100 (default: 38)
  --with-user            Prompt terminal sertakan username (user ~ >)
  --cairo                Pakai Cairo-Dock alih-alih compile Plank Reloaded
  --skip-dock            Lewati instalasi dock bawah
  --skip-spotlight       Lewati instalasi Spotlight
  --skip-tiler           Lewati instalasi Visual Window Tiler (Super+Z)
  --skip-island          Lewati instalasi Dynamic Island
  --skip-terminal        Lewati pengaturan transparansi terminal
  --skip-prompt          Lewati pengaturan prompt '>' ala macOS
  --restore              Kembalikan semua tampilan ke semula
  -h, --help             Tampilkan bantuan ini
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
  exec bash "$SCRIPT_DIR/restore-default.sh"
fi

if ! command -v apt-get >/dev/null 2>&1 || ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (XFCE + X11)."
  exit 1
fi

echo "================================================================"
echo "  Kali Linux XFCE -> macOS Liquid Glass (All-in-One Setup)"
echo "  Mode: $MODE | Radius: ${RADIUS}px | Topbar: ${TOPBAR_SIZE}px"
echo "================================================================"

echo ""
echo ">>> [A] Tema GTK/Icon + Picom Liquid Glass"
bash "$SCRIPT_DIR/install-liquid-glass.sh" "--${MODE}"

echo ""
echo ">>> [B] Merapikan sudut jendela natural (${RADIUS}px) tanpa memotong UI"
bash "$SCRIPT_DIR/fix-rounded-corners.sh" "--radius=${RADIUS}"

if [ "$SKIP_DOCK" -eq 0 ]; then
  echo ""
  echo ">>> [C] Memasang Dock dengan animasi zoom + pin"
  DOCK_ARGS=("--${MODE}")
  [ "$PREFER_CAIRO" -eq 1 ] && DOCK_ARGS+=("--cairo")
  bash "$SCRIPT_DIR/install-zoom-dock.sh" "${DOCK_ARGS[@]}"
fi

echo ""
echo ">>> [D] Merapikan panel atas (kiri: logo, kanan: Wi-Fi/BT/Notif/Baterai/Jam/Lock)"
TOPBAR_ARGS=("--size=${TOPBAR_SIZE}" "--icon-size=${TOPBAR_ICON_SIZE}")
[ "$KEEP_AUDIO" -eq 1 ] && TOPBAR_ARGS+=("--keep-audio")
bash "$SCRIPT_DIR/customize-topbar.sh" "${TOPBAR_ARGS[@]}"

if [ "$SKIP_ISLAND" -eq 0 ]; then
  echo ""
  echo ">>> [D2] Memasang Dynamic Island (tengah atas layar)"
  bash "$SCRIPT_DIR/install-dynamic-island.sh" "--${MODE}"
fi

if [ "$SKIP_SPOTLIGHT" -eq 0 ]; then
  echo ""
  echo ">>> [E] Memasang Spotlight Search (Rofi Liquid Glass)"
  bash "$SCRIPT_DIR/install-spotlight.sh" "--${MODE}" "$SHORTCUT_FLAG"
fi

if [ "$SKIP_TILER" -eq 0 ]; then
  echo ""
  echo ">>> [F] Memasang Visual Window Tiler ala macOS (Super+Z + hover preview)"
  bash "$SCRIPT_DIR/install-window-tiler.sh" "--${MODE}"
fi

if [ "$SKIP_TERMINAL" -eq 0 ]; then
  echo ""
  echo ">>> [G] Menyelaraskan transparansi terminal (QTerminal & xfce4-terminal)"
  bash "$SCRIPT_DIR/style-terminal.sh" "--${MODE}" "--transp=${TRANSP}"
fi

if [ "$SKIP_PROMPT" -eq 0 ]; then
  echo ""
  echo ">>> [H] Mengganti prompt terminal jadi gaya macOS (>)"
  PROMPT_ARGS=()
  [ "$WITH_USER" -eq 1 ] && PROMPT_ARGS+=("--with-user")
  bash "$SCRIPT_DIR/style-prompt-mac.sh" "${PROMPT_ARGS[@]}"
fi

cat <<EOF

================================================================
  SELESAI! Semua tampilan Liquid Glass sudah terpasang.
================================================================
Langkah terakhir:
1. Terapkan prompt '>' di terminal:     exec zsh
2. Restart QTerminal (jika pakai):      tutup semua jendela QTerminal lalu buka lagi
3. Spotlight search:                    tekan ${SHORTCUT_FLAG#--}
4. Dynamic Island:                      hover pill di tengah atas layar
5. Bagi layar visual (hover preview):   tekan Super+Z (atau Super+Panah Kiri/Kanan/Atas/Bawah)
6. Pin app ke dock:                     buka app -> klik kanan di dock -> Keep in Dock
7. Kembalikan semua ke semula:          bash "$SCRIPT_DIR/setup.sh" --restore
EOF
