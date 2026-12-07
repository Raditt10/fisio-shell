# 2. Referensi perintah

```
fisio [opsi global] <perintah> [opsi]
```

| Opsi global | Arti |
|---|---|
| `-y`, `--yes` | Jawab "ya" untuk semua konfirmasi (berguna di skrip/cron) |
| `--no-color` | Matikan warna. Variabel `NO_COLOR` juga dihormati |
| `--color` | Paksa warna, mis. saat keluaran disalurkan ke `less -R` |
| `-h`, `--help` | Bantuan. Setiap perintah juga punya `--help` |
| `-V`, `--version` | Versi |

Tanpa perintah, `fisio` membuka **menu interaktif**. Setelah satu perintah selesai, tekan Enter untuk kembali ke menu, atau `q` / pilih **quit** untuk menutupnya. Beberapa perintah punya alias dan singkatan:

| Perintah | Alias |
|---|---|
| `check` | `health`, `h` |
| `clean` | `c` |
| `port` | `ports`, `p` |
| `project` | `pr` |
| `tidy` | `r` |
| `install` | `i` |

---

## `fisio check`

Pemeriksaan kesehatan sistem dalam satu layar, plus daftar proses dan penghenti proses.

| Opsi | Arti |
|---|---|
| `-w`, `--watch [DETIK]` | Mode pantau, perbarui setiap DETIK (bawaan 2) |
| `-b`, `--brief` | Satu baris ringkas |
| `-j`, `--json` | Keluaran JSON |
| `-n`, `--top N` | Jumlah aplikasi terberat (bawaan 5) |
| `-p`, `--processes [NAMA]` | Semua proses (PID, pengguna, memori PSS, CPU, perintah); NAMA menyaring nama atau perintah |
| `-k`, `--kill <PID\|NAMA>...` | Hentikan proses berdasarkan PID atau nama persis; minta konfirmasi sekali |
| `-f`, `--force` | Pakai SIGKILL langsung (bawaan: SIGTERM, lalu tawarkan SIGKILL) |

Di terminal, setelah laporan muncul, pilih **aplikasi** dengan ↑/↓ untuk melihat semua prosesnya (atau **All processes**), lalu ketik PID atau `all` untuk menghentikannya. PID 1 dan proses fisio sendiri selalu dilewati.

**Yang diukur**

| Metrik | Sumber | Catatan |
|---|---|---|
| CPU | `/proc/stat` | Dua cuplikan dengan jeda 0,5 detik, persentase seluruh inti |
| RAM | `/proc/meminfo` | *Terpakai* = `MemTotal − MemAvailable` |
| Swap & zram | `/proc/meminfo`, `/sys/block/zram*/mm_stat` | Rasio kompresi = data asli ÷ memori terpakai |
| Suhu | `/sys/class/hwmon` (coretemp/k10temp/…) atau `thermal_zone` | Suhu paket CPU |
| Baterai | `/sys/class/power_supply/BAT*` | Persentase & status pengisian |
| Disk | `df` | Sistem berkas virtual (tmpfs, squashfs, snap) diabaikan |
| Aplikasi | `/proc/*/stat`, `/proc/*/smaps_rollup` | Dikelompokkan per nama, memori = **PSS**, CPU = rata-rata selama jeda |

**Saran** muncul bila ambang di [konfigurasi](konfigurasi.md) terlewati, misalnya RAM ≥ 85 %, disk ≥ 90 %, suhu ≥ 80 °C, atau baterai ≤ 20 % saat tidak dicas. fisio juga menyarankan pelindung OOM bila belum ada.

**Contoh JSON**

```json
{
  "host": "laptop",
  "cpu": {"percent": 12, "cores": 16, "model": "AMD Ryzen 7 5825U", "load": [1.31, 1.84, 1.85]},
  "memory": {"total": 16121376768, "used": 10307921920, "percent": 64},
  "swap": {"total": 12348030976, "used": 3328180224, "percent": 27, "zram_ratio": 3.2},
  "temperature_c": 75,
  "battery": {"percent": 97, "status": "not charging"},
  "oom_guard": "earlyoom",
  "disks": [{"mount": "/", "used": 80853766144, "total": 125627793408, "percent": 68}],
  "top_apps": [{"name": "brave", "memory": 8482560000, "cpu_percent": 5.9, "processes": 121}],
  "advice": []
}
```

---

## `fisio clean`

| Opsi | Arti |
|---|---|
| `-n`, `--dry-run` | Hanya pindai |
| `-y`, `--yes` | Bersihkan target ● tanpa bertanya |
| `-a`, `--all` | Sertakan target ○ |
| `-o`, `--only ID,ID` | Hanya target tertentu |
| `-s`, `--skip ID,ID` | Lewati target tertentu |
| `-l`, `--list` | Daftar ID target |
| `-v`, `--verbose` | Rincian (mis. setiap folder `node_modules`) |

**Target**

| ID | Bawaan | Lokasi / perintah | sudo |
|---|---|---|---|
| `trash` | ● | `~/.local/share/Trash` (via `gio trash --empty`) | |
| `thumbnails` | ● | `~/.cache/thumbnails` | |
| `devcache` | ● | `~/.cache/{pip,yarn,go-build,composer,pnpm,deno,node-gyp,typescript}`, `~/.npm/_cacache`, `~/.cargo/registry/cache` | |
| `apt` | ● | `apt-get clean` | ✔ |
| `journal` | ● | `journalctl --vacuum-time=$FISIO_JOURNAL_KEEP` | ✔ |
| `snap` | ● | `snap remove --revision` untuk revisi *disabled* | ✔ |
| `docker` | ● | `docker system prune -f` (volume **tidak** disentuh) | |
| `node_modules` | ● | `node_modules` di folder proyek yang tidak diubah > `FISIO_NODE_MODULES_DAYS` hari | |
| `brew` | ● | `brew cleanup --prune=all -s` | |
| `browser` | ○ | `~/.cache/{google-chrome,chromium,BraveSoftware,mozilla,…}` | |

Saat diminta memilih, ketik nomor (`1 3 5`), tekan **Enter** untuk memilih target ●, `a` untuk semua, atau `q` untuk batal.

---

## `fisio port`

| Bentuk | Arti |
|---|---|
| `fisio port` | Daftar port TCP yang mendengarkan |
| `fisio port NAMA` | Saring daftar berdasarkan nama proses atau perintah |
| `fisio port PORT…` | Detail proses: perintah, folder kerja, pengguna, umur, memori, akses |
| `fisio port --free [MULAI]` | Cetak port bebas pertama ≥ MULAI (bawaan 3000) |

| Opsi | Arti |
|---|---|
| `-k`, `--kill` | Tawarkan penghentian (tetap meminta konfirmasi kecuali `-y`) |
| `-f`, `--force` | Langsung SIGKILL |
| `-u`, `--udp` | Sertakan UDP |

Penghentian dimulai dengan **SIGTERM** agar aplikasi bisa menutup koneksi dengan rapi. Bila proses tidak berhenti dalam 5 detik, fisio menawarkan **SIGKILL**.

---

## `fisio project` / `fp`

| Opsi | Arti |
|---|---|
| `KATA` | Saring berdasarkan path. Jika hanya satu yang cocok, langsung dipilih |
| `-o`, `--open` | Buka di editor (`FISIO_EDITOR` → `code`, `codium`, `cursor`, `zed`, `subl`, `nvim`, `vim`, `nano`) |
| `-p`, `--print` | Cetak path (dipakai `fp`) |
| `-l`, `--list` | Tabel semua proyek |
| `-r`, `--refresh` | Abaikan cache 10 menit |

**Deteksi proyek.** Folder yang berisi `.git` atau salah satu penanda berikut dianggap proyek: `package.json`, `go.mod`, `Cargo.toml`, `pyproject.toml`, `requirements.txt`, `setup.py`, `composer.json`, `pom.xml`, `build.gradle(.kts)`, `Gemfile`, `pubspec.yaml`, `deno.json`, `CMakeLists.txt`, `mix.exs`, `Makefile`, `docker-compose.yml`, `compose.yaml`. Folder bersarang di dalam proyek (mis. paket monorepo), `node_modules`, `vendor`, `.venv`, `target`, `dist`, dan folder tersembunyi dilewati.

Tanpa integrasi shell, `fisio project` membuka **shell baru** di folder terpilih. Ketik `exit` untuk kembali.

---

## `fisio tidy`

| Opsi | Arti |
|---|---|
| `-n`, `--dry-run` | Tampilkan rencana saja |
| `-y`, `--yes` | Rapikan tanpa bertanya |
| `-d`, `--dir DIR` | Folder lain selain Downloads |
| `-u`, `--undo` | Kembalikan perapian terakhir |
| `--old [HARI]` | Buang file lebih tua dari HARI ke Tong Sampah |
| `--schedule install\|hapus\|status` | Timer systemd harian |
| `-v`, `--verbose` | Tampilkan semua nama file |

**Kategori**

| Folder | Ekstensi |
|---|---|
| Images | jpg jpeg png gif webp svg bmp tif(f) heic heif ico avif raw psd xcf |
| Videos | mp4 mkv avi mov webm flv wmv m4v mpg mpeg 3gp |
| Audio | mp3 wav flac ogg oga m4a aac opus wma mid midi |
| Documents | pdf doc(x) xls(x) ppt(x) odt ods odp txt md rtf csv epub pages key numbers tex |
| Archives | zip rar 7z tar gz tgz bz2 xz zst lz lzma cab, `.tar.*` |
| Installers | deb rpm `.pkg.tar.zst` AppImage flatpak(ref) snap exe msi dmg pkg apk iso img run bin |
| Code | py js ts tsx jsx json html css scss sql java kt c h cpp go rs php rb sh ipynb yaml toml xml lua dart swift vue svelte … |
| Fonts | ttf otf woff woff2 eot |
| Other | selain di atas, atau tanpa ekstensi |

---

## `fisio install`

Pasang aplikasi dari file yang kamu unduh. Tanpa argumen, fisio mencari installer di folder Downloads dan `Downloads/Installers/`, lalu kamu memilih dengan ↑/↓.

| Opsi | Arti |
|---|---|
| `FILE...` | Pasang file tertentu (nama saja juga dicari di Downloads) |
| `-l`, `--list` | Tampilkan installer yang ditemukan saja |
| `-n`, `--dry-run` | Tampilkan perintah yang akan dijalankan saja |
| `-y`, `--yes` | Tanpa konfirmasi (sudo tetap meminta kata sandi) |

| Format | Cara memasang | Distro |
|---|---|---|
| `.deb` | `sudo apt-get install -y ./file.deb` | Ubuntu, Debian, Mint, Pop!_OS |
| `.rpm` | `dnf install` / `zypper install` / `alien -i` | Fedora, RHEL, openSUSE; Ubuntu lewat alien |
| `.pkg.tar.zst` | `sudo pacman -U` | Arch, Manjaro, EndeavourOS |
| `.AppImage` | pindah ke `~/Applications`, `chmod +x`, entri menu + ikon | semua |
| `.flatpakref` | `flatpak install --from` | semua (butuh flatpak) |
| `.flatpak` | `flatpak install --bundle` | semua (butuh flatpak) |
| `.snap` | `sudo snap install --dangerous` (+`--classic` bila perlu) | semua (butuh snapd) |

**AppImage.** Entri menu dibuat di `~/.local/share/applications/fisio-<nama>.desktop` dari file `.desktop` bawaan AppImage, dengan ikon yang diambil dari dalamnya. Memasang versi baru dari aplikasi yang sama menggantikan entri lama dan membuang AppImage versi lama ke Tong Sampah. Ubah folder tujuan dengan `FISIO_APPIMAGE_DIR`. Sebagian AppImage butuh `libfuse2` (`sudo apt install libfuse2t64`); fisio memberi tahu bila belum terpasang.

---

## Perintah lain

| Perintah | Arti |
|---|---|
| `fisio doctor` | Periksa dependensi wajib/opsional, konfigurasi, dan integrasi shell |
| `fisio config [show\|project [FOLDER...]\|init\|path]` | Atur letak folder proyek dan lihat konfigurasi |
| `fisio init bash\|zsh` | Cetak fungsi `fp` + pelengkapan untuk di-`eval` |
| `fisio version` | Versi |

## Kode keluar

| Kode | Arti |
|---|---|
| `0` | Berhasil |
| `1` | Gagal (mis. folder tidak ada, izin ditolak, tidak ada proyek) |
| `2` | Penggunaan salah (perintah/port tidak valid) |
| `130` | Dibatalkan pengguna di pemilih |
