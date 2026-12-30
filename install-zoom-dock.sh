#!/usr/bin/env bash
set -euo pipefail

# Animated Zoom + Pinning Liquid Glass Dock for Kali Linux XFCE + X11
# Primary : Plank Reloaded (exact macOS smooth zoom + Keep in Dock + Liquid Glass theme)
# Fallback: Cairo-Dock (OpenGL parabolic zoom + pinning)

MODE="dark"
PREFER_CAIRO=0

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --cairo) PREFER_CAIRO=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-zoom-dock.sh [OPTIONS]

Options:
  --dark   Tema Dark Liquid Glass untuk dock (default)
  --light  Tema Light Liquid Glass untuk dock
  --cairo  Langsung pakai Cairo-Dock (lebih cepat, tanpa compile Plank Reloaded)
  -h, --help Tampilkan bantuan ini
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

if ! find /var/lib/apt/lists -maxdepth 1 -type f -mmin -60 2>/dev/null | grep -q .; then
  sudo apt-get update
fi

check_all_available() {
  local missing=()
  for pkg in "$@"; do
    local cand
    cand="$(apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ {print $2}')"
    if [ -z "$cand" ] || [ "$cand" = "(none)" ]; then
      missing+=("$pkg")
    fi
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    echo "${missing[*]}"
    return 1
  fi
  return 0
}

DOCK_USED=""

remove_old_xfce_dock_panel() {
  python3 - <<'PY'
import re, subprocess

def xf_get(prop):
    r = subprocess.run(["xfconf-query", "-c", "xfce4-panel", "-p", prop], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""

def parse_ints(raw):
    return [int(x.strip()) for x in raw.splitlines() if x.strip().isdigit()]

all_props = subprocess.run(["xfconf-query", "-c", "xfce4-panel", "-lv"], capture_output=True, text=True).stdout
plugin_types = {}
for line in all_props.splitlines():
    m = re.match(r'^/plugins/plugin-(\d+)\s+(\S+)$', line.strip())
    if m:
        plugin_types[int(m.group(1))] = m.group(2)

panels = parse_ints(xf_get("/panels"))
if len(panels) <= 1:
    raise SystemExit(0)

top = panels[0]
keep_panels = [top]
removed = []
for p in panels[1:]:
    pids = parse_ints(xf_get(f"/panels/panel-{p}/plugin-ids"))
    ptypes = {plugin_types.get(pid) for pid in pids}
    if ptypes and ptypes.issubset({"docklike", "tasklist"}):
        removed.append(p)
        subprocess.run(["xfconf-query", "-c", "xfce4-panel", "-p", f"/panels/panel-{p}", "-r", "-R"], capture_output=True)
    else:
        keep_panels.append(p)

if removed:
    subprocess.run(["xfconf-query", "-c", "xfce4-panel", "-p", "/panels", "-r"], capture_output=True)
    cmd = ["xfconf-query", "-c", "xfce4-panel", "-p", "/panels", "-n", "-a"]
    for p in keep_panels:
        cmd.extend(["-t", "int", "-s", str(p)])
    subprocess.run(cmd, check=True)
    print(f"  -> Menghapus dock XFCE lama (panel {', '.join(map(str, removed))}) agar tidak dobel.")
PY
}

setup_plank_theme_and_config() {
  local dark_dir="$HOME/.local/share/plank/themes/LiquidGlass-Dark"
  local light_dir="$HOME/.local/share/plank/themes/LiquidGlass-Light"
  mkdir -p "$dark_dir" "$light_dir" "$HOME/.config/autostart"

  cat > "$dark_dir/dock.theme" <<'EOF'
[PlankTheme]
TopRoundness=20
BottomRoundness=20
LineWidth=1
OuterStrokeColor=255;;255;;255;;72
FillStartColor=26;;32;;48;;115
FillEndColor=18;;22;;34;;140
InnerStrokeColor=255;;255;;255;;46

[PlankDrawingTheme]
HorizPadding=2
TopPadding=2
BottomPadding=3
ItemPadding=3
IndicatorSize=5
IconShadowSize=1
UrgentBounceHeight=1.66
LaunchBounceHeight=0.625
FadeOpacity=1
ClickTime=300
UrgentBounceTime=600
LaunchBounceTime=600
ActiveTime=300
SlideTime=300
FadeTime=250
HideTime=250
GlowSize=30
GlowTime=10000
GlowPulseTime=2000
UrgentHueShift=150
ItemMoveTime=450
CascadeHide=true
BadgeColor=0;;0;;0;;0
EOF

  cat > "$light_dir/dock.theme" <<'EOF'
[PlankTheme]
TopRoundness=20
BottomRoundness=20
LineWidth=1
OuterStrokeColor=255;;255;;255;;190
FillStartColor=245;;248;;255;;135
FillEndColor=230;;236;;250;;155
InnerStrokeColor=255;;255;;255;;120

[PlankDrawingTheme]
HorizPadding=2
TopPadding=2
BottomPadding=3
ItemPadding=3
IndicatorSize=5
IconShadowSize=1
UrgentBounceHeight=1.66
LaunchBounceHeight=0.625
FadeOpacity=1
ClickTime=300
UrgentBounceTime=600
LaunchBounceTime=600
ActiveTime=300
SlideTime=300
FadeTime=250
HideTime=250
GlowSize=30
GlowTime=10000
GlowPulseTime=2000
UrgentHueShift=150
ItemMoveTime=450
CascadeHide=true
BadgeColor=0;;0;;0;;0
EOF

  local theme_name="LiquidGlass-Dark"
  [ "$MODE" = "light" ] && theme_name="LiquidGlass-Light"

  # Keep Plank icons razor sharp in Picom AND exclude Plank's invisible zoom hitbox
  # from Picom blur/rounded-corners (otherwise Picom blurs a giant box at the bottom!)
  local picom_conf="$HOME/.config/picom/picom.conf"
  if [ -f "$picom_conf" ]; then
    python3 - "$picom_conf" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()

changed = False
m_op = re.search(r'(opacity-rule\s*=\s*\[)(.*?)(\];)', text, flags=re.S)
if m_op and "class_g = 'Plank'" not in m_op.group(2):
    new_body = m_op.group(1) + '\n  "100:class_g = \'Plank\'",' + m_op.group(2) + m_op.group(3)
    text = text[:m_op.start()] + new_body + text[m_op.end():]
    changed = True

for block in ("blur-background-exclude", "rounded-corners-exclude", "shadow-exclude"):
    m = re.search(rf'({block}\s*=\s*\[)(.*?)(\];)', text, flags=re.S)
    if m and "class_g = 'Plank'" not in m.group(2):
        new_body = m.group(1) + '\n  "class_g = \'Plank\'",' + m.group(2) + m.group(3)
        text = text[:m.start()] + new_body + text[m.end():]
        changed = True

if changed:
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
PY
    if pgrep -x picom >/dev/null 2>&1; then
      killall picom 2>/dev/null || true
      sleep 0.3
      picom --config "$picom_conf" -b >/dev/null 2>&1 || true
    fi
  fi

  local plank_path="net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/"
  if command -v gsettings >/dev/null 2>&1; then
    gsettings set "$plank_path" position 'bottom' || true
    gsettings set "$plank_path" alignment 'center' || true
    gsettings set "$plank_path" theme "$theme_name" || true
    gsettings set "$plank_path" icon-size 50 || true
    gsettings set "$plank_path" zoom-enabled true || true
    gsettings set "$plank_path" zoom-percent 155 || true
    gsettings set "$plank_path" hide-mode 'window-dodge' || true
  fi

  rm -f "$HOME/.config/autostart/cairo-dock.desktop"
  cat > "$HOME/.config/autostart/plank-dock.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Plank Reloaded Dock
Comment=macOS-style Liquid Glass Dock with zoom animation
Exec=plank
Terminal=false
Hidden=false
X-GNOME-Autostart-enabled=true
EOF

  killall cairo-dock 2>/dev/null || true
  killall plank 2>/dev/null || true
  sleep 0.4
  nohup plank >/dev/null 2>&1 &
}

install_plank_reloaded() {
  local deps=(
    build-essential pkg-config git meson ninja-build valac gettext cmake
    desktop-file-utils libxml2-utils libgtk-3-dev libgee-0.8-dev
    libgnome-menu-3-dev libbamf3-dev libwnck-3-dev libcanberra-dev
    libdbusmenu-glib-dev libdbusmenu-gtk3-dev libxi-dev libxfixes-dev bamfdaemon
  )
  local missing
  if ! missing="$(check_all_available "${deps[@]}")"; then
    echo "  -> Dependensi Plank Reloaded tidak lengkap di repo Kali: $missing"
    return 1
  fi

  echo "[1/3] Memasang dependensi build Plank Reloaded..."
  sudo apt-get install -y --no-install-recommends "${deps[@]}"

  local src_dir="$HOME/.cache/liquid-glass-src/plank-reloaded"
  mkdir -p "$HOME/.cache/liquid-glass-src"
  echo "[2/3] Mengunduh & compile Plank Reloaded..."
  if [ -d "$src_dir/.git" ]; then
    git -C "$src_dir" pull --ff-only || true
  else
    git clone --depth=1 https://github.com/zquestz/plank-reloaded.git "$src_dir"
  fi

  rm -rf "$src_dir/build"
  meson setup --prefix=/usr "$src_dir/build" "$src_dir"
  meson compile -C "$src_dir/build"
  sudo meson install -C "$src_dir/build"
  sudo ldconfig || true
  sudo glib-compile-schemas /usr/share/glib-2.0/schemas 2>/dev/null || true

  echo "[3/3] Menerapkan tema Liquid Glass & zoom animation..."
  setup_plank_theme_and_config
  DOCK_USED="plank-reloaded"
  return 0
}

install_cairo_dock() {
  local missing
  if ! missing="$(check_all_available cairo-dock)"; then
    echo "ERROR: cairo-dock juga tidak tersedia di repo ($missing)."
    return 1
  fi

  echo "[1/2] Memasang Cairo-Dock..."
  local pkgs=(cairo-dock)
  if check_all_available cairo-dock-plug-ins >/dev/null 2>&1; then
    pkgs+=(cairo-dock-plug-ins)
  fi
  sudo apt-get install -y "${pkgs[@]}"

  echo "[2/2] Mengaktifkan autostart & menjalankan Cairo-Dock..."
  mkdir -p "$HOME/.config/autostart"
  rm -f "$HOME/.config/autostart/plank-dock.desktop"
  cat > "$HOME/.config/autostart/cairo-dock.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Cairo-Dock
Comment=Animated zoom dock
Exec=cairo-dock -o
Terminal=false
Hidden=false
X-GNOME-Autostart-enabled=true
EOF

  killall plank 2>/dev/null || true
  killall cairo-dock 2>/dev/null || true
  sleep 0.4
  nohup cairo-dock -o >/dev/null 2>&1 &
  DOCK_USED="cairo-dock"
  return 0
}

if [ "$PREFER_CAIRO" -eq 0 ] && command -v plank >/dev/null 2>&1; then
  echo "Plank sudah terpasang — memperbarui tema Liquid Glass & animasi zoom..."
  setup_plank_theme_and_config
  DOCK_USED="plank-reloaded"
elif [ "$PREFER_CAIRO" -eq 0 ]; then
  if ! install_plank_reloaded; then
    echo "Fallback ke Cairo-Dock (animasi zoom OpenGL & pin)..."
    install_cairo_dock
  fi
else
  install_cairo_dock
fi

remove_old_xfce_dock_panel
xfce4-panel -r >/dev/null 2>&1 || true

cat <<EOF

Selesai! Dock animasi zoom + pin ($DOCK_USED) sudah aktif.

Cara pakai:
EOF
if [ "$DOCK_USED" = "plank-reloaded" ]; then
  cat <<'EOF'
- Pin aplikasi      : Buka aplikasi -> Klik Kanan ikonnya di dock -> "Keep in Dock".
- Hapus dari dock   : Drag ikon keluar dock ke atas lalu lepas.
- Ubah urutan ikon  : Drag kiri/kanan langsung di dock.
- Atur zoom/ukuran  : Tahan Ctrl + Klik Kanan di dock -> "Preferences" (atau 'plank --preferences').
EOF
else
  cat <<'EOF'
- Pin aplikasi      : Drag ikon dari menu ke dock, atau klik kanan ikon aplikasi yang aktif -> "Make it a launcher".
- Hapus dari dock   : Klik kanan ikon -> Remove.
- Atur zoom/tema    : Klik kanan dock -> Cairo-Dock -> Configure (pilih mode Parabolic / Zoom + tema Glass).
EOF
fi
