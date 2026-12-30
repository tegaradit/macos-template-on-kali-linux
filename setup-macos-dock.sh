#!/usr/bin/env bash
set -euo pipefail

# macOS-style Liquid Glass Dock for Kali Linux XFCE + X11 (NO Plank needed!)
# Uses native XFCE Panel 2 + xfce4-docklike-plugin (supported in Kali Rolling).
# - TOP BAR (Panel 1): Clock, Wi-Fi, volume, battery, settings, menu
# - BOTTOM DOCK (Panel 2): Floating Liquid Glass app dock (pinned + running apps)

MODE="dark"
CLEAN_TOP=0

for arg in "$@"; do
  case "$arg" in
    --light) MODE="light" ;;
    --dark) MODE="dark" ;;
    --clean-top) CLEAN_TOP=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./setup-macos-dock.sh [OPTIONS]

Options:
  --dark       Tema Dock Dark Liquid Glass (default)
  --light      Tema Dock Light Liquid Glass
  --clean-top  Hapus tombol daftar aplikasi (Window Buttons / tasklist) di panel atas
               agar aplikasi hanya muncul di dock bawah (jam & settings tetap di atas)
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

echo "[1/5] Memasang xfce4-docklike-plugin..."
if ! find /var/lib/apt/lists -maxdepth 1 -type f -mmin -60 2>/dev/null | grep -q .; then
  sudo apt-get update
fi

DOCK_PLUGIN="docklike"
DOCK_CAND="$(apt-cache policy xfce4-docklike-plugin 2>/dev/null | awk '/Candidate:/ {print $2}')"
if [ -n "$DOCK_CAND" ] && [ "$DOCK_CAND" != "(none)" ]; then
  sudo apt-get install -y xfce4-docklike-plugin
else
  echo "  -> xfce4-docklike-plugin tidak ditemukan di repo; fallback ke tasklist ikon bawaan XFCE."
  DOCK_PLUGIN="tasklist"
fi

BACKUP_FILE="$HOME/.config/liquid-glass-backup/panel-backup-$(date +%Y%m%d-%H%M%S).txt"
mkdir -p "$HOME/.config/liquid-glass-backup" "$HOME/.config/gtk-3.0"
echo "[2/5] Membackup konfigurasi panel XFCE ke $BACKUP_FILE..."
xfconf-query -c xfce4-panel -lv > "$BACKUP_FILE" 2>/dev/null || true

echo "[3/5] Mengatur panel atas & membuat dock Liquid Glass di bawah..."
python3 - "$DOCK_PLUGIN" "$CLEAN_TOP" <<'PY'
import re, subprocess, sys

dock_plugin = sys.argv[1]
clean_top = sys.argv[2] == "1"

def xf_get(prop):
    r = subprocess.run(
        ["xfconf-query", "-c", "xfce4-panel", "-p", prop],
        capture_output=True, text=True
    )
    return r.stdout if r.returncode == 0 else ""

def xf_get_all():
    r = subprocess.run(
        ["xfconf-query", "-c", "xfce4-panel", "-lv"],
        capture_output=True, text=True
    )
    return r.stdout if r.returncode == 0 else ""

def xf_set(prop, typ, val):
    r = subprocess.run(
        ["xfconf-query", "-c", "xfce4-panel", "-p", prop, "-s", str(val)],
        capture_output=True, text=True
    )
    if r.returncode != 0:
        subprocess.run(
            ["xfconf-query", "-c", "xfce4-panel", "-p", prop, "-n", "-t", typ, "-s", str(val)],
            check=True
        )

def xf_set_int_array(prop, items):
    subprocess.run(["xfconf-query", "-c", "xfce4-panel", "-p", prop, "-r"], capture_output=True)
    cmd = ["xfconf-query", "-c", "xfce4-panel", "-p", prop, "-n", "-a"]
    for i in items:
        cmd.extend(["-t", "int", "-s", str(i)])
    subprocess.run(cmd, check=True)

def parse_int_array(raw):
    return [int(line.strip()) for line in raw.splitlines() if line.strip().isdigit()]

all_props = xf_get_all()
existing_panels = parse_int_array(xf_get("/panels"))
if not existing_panels:
    existing_panels = [1]

top_panel = existing_panels[0]

# Find existing plugin IDs
used_plugin_ids = set()
plugin_types = {}
for line in all_props.splitlines():
    m = re.match(r'^/plugins/plugin-(\d+)\s+(\S+)$', line.strip())
    if m:
        pid = int(m.group(1))
        used_plugin_ids.add(pid)
        plugin_types[pid] = m.group(2)

# Find if a dock panel already exists (different from top_panel containing docklike)
dock_panel = None
for p in existing_panels:
    if p == top_panel:
        continue
    pids = parse_int_array(xf_get(f"/panels/panel-{p}/plugin-ids"))
    if any(plugin_types.get(pid) == "docklike" for pid in pids):
        dock_panel = p
        break

if dock_panel is None:
    dock_panel = max(existing_panels) + 1
    existing_panels.append(dock_panel)
    xf_set_int_array("/panels", existing_panels)

# Optionally remove tasklist (Window Buttons) from top panel
if clean_top:
    top_pids = parse_int_array(xf_get(f"/panels/panel-{top_panel}/plugin-ids"))
    new_top_pids = [pid for pid in top_pids if plugin_types.get(pid) != "tasklist"]
    if new_top_pids and len(new_top_pids) != len(top_pids):
        xf_set_int_array(f"/panels/panel-{top_panel}/plugin-ids", new_top_pids)
        removed = [str(pid) for pid in top_pids if pid not in new_top_pids]
        print(f"  -> Menghapus Window Buttons (tasklist) dari panel-{top_panel}: ID {', '.join(removed)}")

# Ensure dock plugin exists on dock_panel
dock_pids = parse_int_array(xf_get(f"/panels/panel-{dock_panel}/plugin-ids"))
if not any(plugin_types.get(pid) == dock_plugin for pid in dock_pids):
    new_pid = max(used_plugin_ids, default=0) + 1
    xf_set(f"/plugins/plugin-{new_pid}", "string", dock_plugin)
    if dock_plugin == "tasklist":
        xf_set(f"/plugins/plugin-{new_pid}/show-labels", "bool", "false")
        xf_set(f"/plugins/plugin-{new_pid}/grouping", "uint", "1")
        xf_set(f"/plugins/plugin-{new_pid}/flat-buttons", "bool", "true")
    dock_pids = [new_pid]
    xf_set_int_array(f"/panels/panel-{dock_panel}/plugin-ids", dock_pids)

# Configure dock_panel as bottom-center floating macOS-style dock
xf_set(f"/panels/panel-{dock_panel}/mode", "uint", "0")
xf_set(f"/panels/panel-{dock_panel}/position", "string", "p=10;x=0;y=0")
xf_set(f"/panels/panel-{dock_panel}/position-locked", "bool", "true")
xf_set(f"/panels/panel-{dock_panel}/size", "uint", "52")
xf_set(f"/panels/panel-{dock_panel}/icon-size", "uint", "38")
xf_set(f"/panels/panel-{dock_panel}/length", "uint", "1")
xf_set(f"/panels/panel-{dock_panel}/length-adjust", "bool", "true")
xf_set(f"/panels/panel-{dock_panel}/autohide-behavior", "uint", "1")
xf_set(f"/panels/panel-{dock_panel}/nrows", "uint", "1")
xf_set(f"/panels/panel-{dock_panel}/span-monitors", "bool", "false")
xf_set(f"/panels/panel-{dock_panel}/background-style", "uint", "0")

print(f"  -> Top bar (jam & settings) tetap di panel-{top_panel}")
print(f"  -> Bottom dock ({dock_plugin}) dibuat di panel-{dock_panel}")
PY

echo "[4/5] Menambahkan styling Liquid Glass khusus dock di ~/.config/gtk-3.0/gtk.css..."
GTK_CSS="$HOME/.config/gtk-3.0/gtk.css"
touch "$GTK_CSS"

python3 - "$GTK_CSS" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as f:
    text = f.read()
text = re.sub(r'/\* BEGIN LIQUID GLASS DOCK \*/.*?/\* END LIQUID GLASS DOCK \*/\n?', '', text, flags=re.S)
with open(path, 'w', encoding='utf-8') as f:
    f.write(text)
PY

if [ "$MODE" = "dark" ]; then
  DOCK_BG="rgba(22, 26, 38, 0.44)"
  DOCK_BORDER="rgba(255, 255, 255, 0.25)"
  DOCK_HI="rgba(255, 255, 255, 0.28)"
  DOCK_HOVER="rgba(255, 255, 255, 0.16)"
else
  DOCK_BG="rgba(246, 249, 255, 0.52)"
  DOCK_BORDER="rgba(255, 255, 255, 0.78)"
  DOCK_HI="rgba(255, 255, 255, 0.85)"
  DOCK_HOVER="rgba(0, 110, 255, 0.14)"
fi

cat >> "$GTK_CSS" <<EOF
/* BEGIN LIQUID GLASS DOCK */
.xfce4-panel.background {
  background-color: ${DOCK_BG};
  border: 1px solid ${DOCK_BORDER};
  border-radius: 18px;
  box-shadow: inset 0 1px 0 ${DOCK_HI}, 0 10px 28px rgba(0, 0, 0, 0.26);
}

#docklike-plugin button,
.xfce4-panel button.toggle {
  border-radius: 12px;
  margin: 3px 2px;
  transition: all 140ms ease;
}

#docklike-plugin button:hover,
.xfce4-panel button.toggle:hover {
  background-color: ${DOCK_HOVER};
}
/* END LIQUID GLASS DOCK */
EOF

echo "[5/5] Memuat ulang panel XFCE..."
xfce4-panel -r >/dev/null 2>&1 || true

cat <<EOF

Selesai! Layout ala macOS sudah aktif (tanpa perlu Plank):
- Atas  : Jam, Wi-Fi, volume, baterai, pengaturan & menu tetap di panel atas.
- Bawah : Dock aplikasi mengambang dengan efek Liquid Glass ($DOCK_PLUGIN) dan auto-hide cerdas.

Tips:
- Pin aplikasi ke dock bawah: buka aplikasi -> Klik Kanan ikonnya di dock -> "Pin to Dock".
- Kalau posisi dock belum pas di tengah bawah atau mau atur ukuran ikon:
    Klik kanan area kosong di dock -> Panel -> Panel Preferences.
- Backup panel sebelum perubahan tersimpan di:
    $BACKUP_FILE
EOF
