# Kali XFCE Liquid Glass

Satu perintah untuk mengubah desktop **Kali Linux / Debian (XFCE + X11)** menjadi tampilan **macOS Liquid Glass** lengkap: tema kaca transparan, **Picom** `dual_kawase` blur + sudut membulat natural (tanpa memotong UI), **Plank Reloaded** dock dengan animasi zoom + pin, panel atas minimalis, **Spotlight** (`Super + Space`), **Visual Window Tiler** (`Super + Z` dengan gambar layout & hover preview), terminal *frosted glass*, dan prompt `>` ala macOS.

## One-Command Install

```bash
git clone https://github.com/tegaradit/macos-template-on-kali-linux.git ~/Projects/liquid-glass && bash ~/Projects/liquid-glass/setup.sh
```

Atau jika sudah ada di folder lokal:

```bash
bash ~/Projects/liquid-glass/setup.sh
```

## Opsi `setup.sh`

| Opsi | Fungsi |
| --- | --- |
| `--dark` | Mode gelap Liquid Glass *(default)* |
| `--light` | Mode terang Liquid Glass |
| `--super-space` | Shortcut Spotlight `Super + Space` *(default)* |
| `--alt-space` | Shortcut Spotlight `Alt + Space` |
| `--topbar-size=38` | Tinggi panel atas dalam px *(default: `38`)* |
| `--topbar-icon-size=22` | Ukuran ikon panel atas dalam px *(default: `22`)* |
| `--keep-audio` | Tetap tampilkan ikon volume di panel atas |
| `--radius=12` | Radius sudut jendela Picom *(default: `12` px)* |
| `--transp=38` | Transparansi background terminal 0–100 *(default: `38`%)* |
| `--with-user` | Prompt terminal menyertakan username (`user ~ >`) |
| `--cairo` | Langsung pakai Cairo-Dock (tanpa compile Plank Reloaded) |
| `--skip-dock` | Lewati instalasi dock bawah |
| `--skip-spotlight` | Lewati instalasi Spotlight |
| `--skip-tiler` | Lewati instalasi Visual Window Tiler (`Super + Z`) |
| `--skip-island` | Lewati instalasi Dynamic Island |
| `--skip-terminal` | Lewati konfigurasi transparansi terminal |
| `--skip-prompt` | Lewati penggantian prompt terminal `>` |
| `--restore` | Kembalikan semua pengaturan ke semula |

## Restore / Rollback

```bash
bash ~/Projects/liquid-glass/setup.sh --restore && exec zsh
```

## Fitur & Catatan

- **Kompatibel Kali Rolling:** Otomatis melewati paket GTK2 legacy (`gtk2-engines-murrine`, dll.) yang sudah dihapus dari repo Debian Testing / Kali Rolling.
- **Dock Animasi Zoom + Pin:** Membangun **Plank Reloaded** (fallback otomatis ke **Cairo-Dock**) dan mengecualikan `class_g = 'Plank'` dari blur/shadow/rounded-corners Picom agar tidak muncul kotak blur besar di bawah layar.
- **Sudut Natural (Tidak Terpotong):** Radius `12px` dengan pengecualian untuk jendela *maximized*, *fullscreen*, menu/popup, tooltip, Plank, dan aplikasi CSD/GTK (`_GTK_FRAME_EXTENTS`).
- **Topbar Minimalis:** Kiri hanya ikon logo menu (tanpa teks); kanan hanya Wi-Fi & Bluetooth, Notifikasi, Baterai, Jam, dan tombol Lock.
- **Terminal Frosted Glass:** Opacity jendela `100%` di Picom agar teks tetap tajam, transparansi hanya pada background (`Kali-Dark` agar tidak pernah fallback ke putih).
- **Prompt macOS (`>`):** Single-line prompt bersih untuk `zsh` dan `bash` dengan info branch git.

## Struktur Script Modular

- `setup.sh` — Master installer (menjalankan semuanya sekaligus)
- `install-liquid-glass.sh` — Tema GTK/Icon (**MacTahoe**, fallback **WhiteSur**) + Picom + GTK3 CSS
- `fix-rounded-corners.sh` — Penyetelan sudut membulat natural Picom & GTK3
- `install-zoom-dock.sh` — Dock animasi zoom & pin (**Plank Reloaded** / **Cairo-Dock**)
- `customize-topbar.sh` — Pembersihan & ukuran panel atas XFCE
- `install-spotlight.sh` — Launcher pencarian ala Spotlight (**Rofi**)
- `install-dynamic-island.sh` — **Dynamic Island** di tengah atas (hover animasi, media playerctl, volume, aksi cepat)
- `install-window-tiler.sh` — Visual Window Tiler (`Super + Z` dengan gambar layout & hover preview + `Super + Panah`)
- `style-terminal.sh` — Transparansi **QTerminal** & **xfce4-terminal**
- `style-prompt-mac.sh` — Prompt `>` ala macOS (`--restore` untuk kembali ke Kali)
- `restore-default.sh` / `remove-spotlight.sh` — Rollback semua pengaturan
- `setup-macos-dock.sh` — Alternatif dock statis ringan berbasis `xfce4-docklike-plugin`

## Tips Singkat

- **Pin aplikasi di Plank:** buka aplikasinya → Klik Kanan ikonnya di dock → **Keep in Dock** (drag keluar ke atas untuk hapus).
- **Atur dock Plank:** tahan `Ctrl` + Klik Kanan di dock → **Preferences** (atau `plank --preferences`).
- **QTerminal tidak langsung berubah:** tutup semua jendela QTerminal lalu buka ulang, atau pilih `Kali-Dark` + transparansi `38%` di **File → Preferences → Appearance** (`Ctrl+Shift+M` jika menu bar tersembunyi).
- **Logo Linux/Tux di kiri topbar:** Klik Kanan ikon kiri → **Properties** → **Icon** → cari `linux` atau `start-here`.
- **Browser agar sudut paling native:** matikan *Title Bar* di Firefox / *Use system title bar and borders* di Chrome/Chromium.

## Cara Upload ke GitHub

```bash
cd ~/Projects/liquid-glass
gh repo create kali-liquid-glass --public --source=. --remote=origin --push
```

Atau tanpa `gh` CLI (buat repo kosong dulu di GitHub, lalu):

```bash
cd ~/Projects/liquid-glass
git remote add origin https://github.com/tegaradit/macos-template-on-kali-linux.git
git push -u origin main
```
