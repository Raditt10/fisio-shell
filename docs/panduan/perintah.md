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

Tanpa perintah, `fisio` membuka **menu interaktif**. Setelah satu perintah selesai, tekan Enter untuk kembali ke menu, atau `q` / pilih **keluar** untuk menutupnya. Setiap perintah punya alias bahasa Inggris dan singkatan:

| Perintah | Alias |
|---|---|
| `cek` | `check`, `sehat`, `health`, `h` |
| `bersih` | `clean`, `c` |
| `port` | `ports`, `p` |
| `proyek` | `project`, `pr` |
| `rapikan` | `tidy`, `r` |
| `doctor` | `dokter` |

---

## `fisio cek`

Pemeriksaan kesehatan sistem dalam satu layar, plus daftar proses dan penghenti proses. Nama lama `sehat` masih berjalan.

| Opsi | Arti |
|---|---|
| `-w`, `--pantau [DETIK]` | Mode pantau, perbarui setiap DETIK (bawaan 2) |
| `-r`, `--ringkas` | Satu baris ringkas |
| `-j`, `--json` | Keluaran JSON |
| `-n`, `--top N` | Jumlah aplikasi terberat (bawaan 5) |
| `-p`, `--proses [NAMA]` | Semua proses (PID, pengguna, memori PSS, CPU, perintah); NAMA menyaring nama atau perintah |
| `-k`, `--matikan <PID\|NAMA>...` | Hentikan proses berdasarkan PID atau nama persis; minta konfirmasi sekali |
| `-f`, `--paksa` | Pakai SIGKILL langsung (bawaan: SIGTERM, lalu tawarkan SIGKILL) |

Di terminal, setelah laporan muncul, ketik **nomor aplikasi** untuk melihat semua prosesnya (atau `p` untuk semua proses), lalu ketik PID atau `semua` untuk menghentikannya. PID 1 dan proses fisio sendiri selalu dilewati.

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
  "battery": {"percent": 97, "status": "tidak mengisi"},
  "oom_guard": "earlyoom",
  "disks": [{"mount": "/", "used": 80853766144, "total": 125627793408, "percent": 68}],
  "top_apps": [{"name": "brave", "memory": 8482560000, "cpu_percent": 5.9, "processes": 121}],
  "advice": []
}
```

---

## `fisio bersih`

| Opsi | Arti |
|---|---|
| `-n`, `--uji`, `--dry-run` | Hanya pindai |
| `-y`, `--yes` | Bersihkan target ● tanpa bertanya |
| `-a`, `--semua` | Sertakan target ○ |
| `-o`, `--hanya ID,ID` | Hanya target tertentu |
| `-s`, `--lewati ID,ID` | Lewati target tertentu |
| `-l`, `--daftar` | Daftar ID target |
| `-v`, `--detail` | Rincian (mis. setiap folder `node_modules`) |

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
| `fisio port --bebas [MULAI]` | Cetak port bebas pertama ≥ MULAI (bawaan 3000) |

| Opsi | Arti |
|---|---|
| `-k`, `--matikan` | Tawarkan penghentian (tetap meminta konfirmasi kecuali `-y`) |
| `-f`, `--paksa` | Langsung SIGKILL |
| `-u`, `--udp` | Sertakan UDP |

Penghentian dimulai dengan **SIGTERM** agar aplikasi bisa menutup koneksi dengan rapi. Bila proses tidak berhenti dalam 5 detik, fisio menawarkan **SIGKILL**.

---

## `fisio proyek` / `fp`

| Opsi | Arti |
|---|---|
| `KATA` | Saring berdasarkan path. Jika hanya satu yang cocok, langsung dipilih |
| `-o`, `--buka` | Buka di editor (`FISIO_EDITOR` → `code`, `codium`, `cursor`, `zed`, `subl`, `nvim`, `vim`, `nano`) |
| `-p`, `--cetak` | Cetak path (dipakai `fp`) |
| `-l`, `--daftar` | Tabel semua proyek |
| `-r`, `--segarkan` | Abaikan cache 10 menit |

**Deteksi proyek.** Folder yang berisi `.git` atau salah satu penanda berikut dianggap proyek: `package.json`, `go.mod`, `Cargo.toml`, `pyproject.toml`, `requirements.txt`, `setup.py`, `composer.json`, `pom.xml`, `build.gradle(.kts)`, `Gemfile`, `pubspec.yaml`, `deno.json`, `CMakeLists.txt`, `mix.exs`, `Makefile`, `docker-compose.yml`, `compose.yaml`. Folder bersarang di dalam proyek (mis. paket monorepo), `node_modules`, `vendor`, `.venv`, `target`, `dist`, dan folder tersembunyi dilewati.

Tanpa integrasi shell, `fisio proyek` membuka **shell baru** di folder terpilih. Ketik `exit` untuk kembali.

---

## `fisio rapikan`

| Opsi | Arti |
|---|---|
| `-n`, `--uji` | Tampilkan rencana saja |
| `-y`, `--yes` | Rapikan tanpa bertanya |
| `-d`, `--folder DIR` | Folder lain selain Downloads |
| `-u`, `--batal` | Kembalikan perapian terakhir |
| `--lama [HARI]` | Buang file lebih tua dari HARI ke Tong Sampah |
| `--jadwal pasang\|hapus\|status` | Timer systemd harian |
| `-v`, `--detail` | Tampilkan semua nama file |

**Kategori**

| Folder | Ekstensi |
|---|---|
| Gambar | jpg jpeg png gif webp svg bmp tif(f) heic heif ico avif raw psd xcf |
| Video | mp4 mkv avi mov webm flv wmv m4v mpg mpeg 3gp |
| Audio | mp3 wav flac ogg oga m4a aac opus wma mid midi |
| Dokumen | pdf doc(x) xls(x) ppt(x) odt ods odp txt md rtf csv epub pages key numbers tex |
| Arsip | zip rar 7z tar gz tgz bz2 xz zst lz lzma cab, `.tar.*` |
| Installer | deb rpm AppImage flatpak(ref) snap exe msi dmg pkg apk iso img run bin |
| Kode | py js ts tsx jsx json html css scss sql java kt c h cpp go rs php rb sh ipynb yaml toml xml lua dart swift vue svelte … |
| Font | ttf otf woff woff2 eot |
| Lainnya | selain di atas, atau tanpa ekstensi |

---

## Perintah lain

| Perintah | Arti |
|---|---|
| `fisio doctor` | Periksa dependensi wajib/opsional, konfigurasi, dan integrasi shell |
| `fisio config [show\|proyek [FOLDER...]\|init\|path]` | Atur letak folder proyek dan lihat konfigurasi |
| `fisio init bash\|zsh` | Cetak fungsi `fp` + pelengkapan untuk di-`eval` |
| `fisio version` | Versi |

## Kode keluar

| Kode | Arti |
|---|---|
| `0` | Berhasil |
| `1` | Gagal (mis. folder tidak ada, izin ditolak, tidak ada proyek) |
| `2` | Penggunaan salah (perintah/port tidak valid) |
| `130` | Dibatalkan pengguna di pemilih |
