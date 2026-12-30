#!/usr/bin/env bash
set -euo pipefail

# Customize XFCE Top Bar strictly to:
#   LEFT  : Linux/menu icon only (no text label)
#   RIGHT : Wi-Fi & Bluetooth (systray/statusnotifier), Notif, Battery, Clock, Lock
# Removes CPU usage, tasklist, launchers, pager, etc.

KEEP_AUDIO=0
PANEL_SIZE=38
ICON_SIZE=22
for arg in "$@"; do
  case "$arg" in
    --keep-audio) KEEP_AUDIO=1 ;;
    --size=*) PANEL_SIZE="${arg#*=}" ;;
    --icon-size=*) ICON_SIZE="${arg#*=}" ;;
    -h|--help)
      cat <<'EOF'
Usage: ./customize-topbar.sh [OPTIONS]

Options:
  --keep-audio      Tetap tampilkan ikon volume/suara (pulseaudio) di panel atas
  --size=PX         Tinggi panel atas dalam px (default: 38)
  --icon-size=PX    Ukuran ikon panel atas dalam px (default: 22)
  -h, --help        Tampilkan bantuan ini
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg"
      exit 1
      ;;
  esac
done

if ! command -v xfconf-query >/dev/null 2>&1; then
  echo "ERROR: Script ini harus dijalankan di terminal Linux asli (host XFCE)."
  exit 1
fi

BACKUP_DIR="$HOME/.config/liquid-glass-backup"
mkdir -p "$BACKUP_DIR"
BACKUP_FILE="$BACKUP_DIR/panel-before-topbar-$(date +%Y%m%d-%H%M%S).txt"
echo "[1/3] Membackup konfigurasi panel XFCE ke $BACKUP_FILE..."
xfconf-query -c xfce4-panel -lv > "$BACKUP_FILE" 2>/dev/null || true

echo "[2/3] Membersihkan panel atas (hapus CPU usage, pinned apps, tasklist, dll)..."
python3 - "$KEEP_AUDIO" "$PANEL_SIZE" "$ICON_SIZE" <<'PY'
import re, subprocess, sys

keep_audio = sys.argv[1] == "1"
panel_size = int(sys.argv[2])
icon_size = int(sys.argv[3])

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

def xf_set_array(prop, typ, items):
    subprocess.run(["xfconf-query", "-c", "xfce4-panel", "-p", prop, "-r"], capture_output=True)
    cmd = ["xfconf-query", "-c", "xfce4-panel", "-p", prop, "-n", "-a"]
    for i in items:
        cmd.extend(["-t", typ, "-s", str(i)])
    subprocess.run(cmd, check=True)

def parse_int_array(raw):
    return [int(line.strip()) for line in raw.splitlines() if line.strip().isdigit()]

all_props = xf_get_all()
panels = parse_int_array(xf_get("/panels"))
if not panels:
    panels = [1]
top_panel = panels[0]

plugin_types = {}
used_ids = set()
for line in all_props.splitlines():
    m = re.match(r'^/plugins/plugin-(\d+)\s+(\S+)$', line.strip())
    if m:
        pid = int(m.group(1))
        used_ids.add(pid)
        plugin_types[pid] = m.group(2)

top_pids = parse_int_array(xf_get(f"/panels/panel-{top_panel}/plugin-ids"))

def next_id():
    nid = max(used_ids, default=0) + 1
    used_ids.add(nid)
    return nid

def find_in_top_or_all(target_types):
    for pid in top_pids:
        if plugin_types.get(pid) in target_types:
            return pid
    for pid, ptype in sorted(plugin_types.items()):
        if ptype in target_types:
            return pid
    return None

# LEFT: Logo / Menu icon only
left_pid = find_in_top_or_all({"whiskermenu", "applicationsmenu"})
if left_pid is not None:
    ptype = plugin_types[left_pid]
    if ptype == "whiskermenu":
        xf_set(f"/plugins/plugin-{left_pid}/show-button-title", "bool", "false")
        xf_set(f"/plugins/plugin-{left_pid}/show-button-icon", "bool", "true")
    elif ptype == "applicationsmenu":
        xf_set(f"/plugins/plugin-{left_pid}/show-button-title", "bool", "false")
else:
    left_pid = next_id()
    xf_set(f"/plugins/plugin-{left_pid}", "string", "applicationsmenu")
    xf_set(f"/plugins/plugin-{left_pid}/show-button-title", "bool", "false")
    plugin_types[left_pid] = "applicationsmenu"

# Expanding transparent spacer
sep_pid = next_id()
xf_set(f"/plugins/plugin-{sep_pid}", "string", "separator")
xf_set(f"/plugins/plugin-{sep_pid}/expand", "bool", "true")
xf_set(f"/plugins/plugin-{sep_pid}/style", "uint", "0")
plugin_types[sep_pid] = "separator"

# RIGHT items: Wi-Fi & Bluetooth (systray/statusnotifier), Notif, Battery, (optional Audio), Clock, Lock
right_pids = []
for group in [
    {"systray", "statusnotifier"},
    {"notification-plugin"},
    {"power-manager-plugin"},
]:
    pid = find_in_top_or_all(group)
    if pid is not None and pid not in right_pids:
        right_pids.append(pid)

# Keep both systray and statusnotifier if both exist on top_panel (Wi-Fi/Bluetooth sometimes split across them)
for ptype_name in ("systray", "statusnotifier"):
    for pid in top_pids:
        if plugin_types.get(pid) == ptype_name and pid not in right_pids:
            right_pids.insert(0, pid)

if keep_audio:
    audio_pid = find_in_top_or_all({"pulseaudio", "mixer"})
    if audio_pid is not None and audio_pid not in right_pids:
        right_pids.append(audio_pid)

# Clock
clock_pid = find_in_top_or_all({"clock"})
if clock_pid is None:
    clock_pid = next_id()
    xf_set(f"/plugins/plugin-{clock_pid}", "string", "clock")
    plugin_types[clock_pid] = "clock"
right_pids.append(clock_pid)

# Lock button (actions plugin)
actions_pid = find_in_top_or_all({"actions"})
if actions_pid is None:
    actions_pid = next_id()
    xf_set(f"/plugins/plugin-{actions_pid}", "string", "actions")
    xf_set(f"/plugins/plugin-{actions_pid}/appearance", "uint", "0")
    xf_set_array(f"/plugins/plugin-{actions_pid}/items", "string", [
        "+lock-screen", "-switch-user", "-separator", "-suspend",
        "-hibernate", "-hybrid-sleep", "-separator", "-shutdown",
        "-restart", "-separator", "-logout", "-logout-dialog"
    ])
    plugin_types[actions_pid] = "actions"
right_pids.append(actions_pid)

new_order = [left_pid, sep_pid] + right_pids
xf_set_array(f"/panels/panel-{top_panel}/plugin-ids", "int", new_order)

# Make sure top panel is comfortable height, full width, locked at top
xf_set(f"/panels/panel-{top_panel}/size", "uint", str(panel_size))
xf_set(f"/panels/panel-{top_panel}/icon-size", "uint", str(icon_size))
xf_set(f"/panels/panel-{top_panel}/length", "uint", "100")
xf_set(f"/panels/panel-{top_panel}/length-adjust", "bool", "false")
xf_set(f"/panels/panel-{top_panel}/position-locked", "bool", "true")

kept_desc = [f"{pid}:{plugin_types.get(pid, '?')}" for pid in new_order]
removed_desc = [f"{pid}:{plugin_types.get(pid, '?')}" for pid in top_pids if pid not in new_order]

print(f"  -> Disimpan di panel-{top_panel}  : {', '.join(kept_desc)}")
print(f"  -> Dihapus dari panel-{top_panel} : {', '.join(removed_desc) if removed_desc else '(tidak ada)'}")
PY

echo "[3/3] Memuat ulang panel XFCE..."
xfce4-panel -r >/dev/null 2>&1 || true

cat <<EOF

Selesai! Panel atas sekarang hanya menampilkan:
- Kiri  : Ikon logo menu (tanpa teks).
          Untuk mengganti ikon jadi logo Linux/Tux:
          Klik kanan ikon kiri -> Properties -> Icon -> cari "linux" atau "start-here".
- Kanan : Wi-Fi & Bluetooth (systray), Notifikasi, Baterai, Jam, dan tombol Lock.

Jika tombol Lock menampilkan ikon logout juga, klik kanan tombol Lock -> Properties ->
sisakan centang "Lock Screen" saja.
Backup tersimpan di: $BACKUP_FILE
EOF
