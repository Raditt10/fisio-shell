<div align="center">

<img src="docs/assets/banner.png" alt="fisio — Rawat sistem Linux kamu dari terminal" width="100%">

<p>
  <a href="https://github.com/Raditt10/fisio/actions/workflows/ci.yml"><img src="https://github.com/Raditt10/fisio/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/lisensi-MIT-2dd4bf.svg" alt="Lisensi MIT"></a>
  <img src="https://img.shields.io/badge/bash-%E2%89%A5%204.0-4ade80.svg?logo=gnubash&logoColor=white" alt="Bash 4+">
  <img src="https://img.shields.io/badge/platform-Linux-0f172a.svg?logo=linux&logoColor=white" alt="Linux">
  <img src="https://img.shields.io/badge/dependensi-nol-2dd4bf.svg" alt="Tanpa dependensi">
</p>

<p><b>Satu perintah untuk merawat laptop Linux-mu.</b><br>
Pantau kesehatan sistem, bersihkan sampah, kelola port, lompat ke proyek,<br>dan rapikan folder Downloads, semuanya dari terminal dengan aman.</p>

<p>
  <a href="#-instalasi">Instalasi</a> ·
  <a href="#-fitur">Fitur</a> ·
  <a href="#-penggunaan">Penggunaan</a> ·
  <a href="https://raditt10.github.io/fisio/">Situs</a> ·
  <a href="docs/panduan/README.md">Panduan lengkap</a> ·
  <a href="#-faq">FAQ</a>
</p>

<img src="docs/assets/preview/menu.png" alt="Menu interaktif fisio" width="720">

</div>

---

## ✨ Fitur

| | Perintah | Kegunaan |
|---|---|---|
| 🩺 | **`fisio sehat`** | CPU, RAM, swap/zram, suhu, disk, baterai, dan aplikasi paling boros dalam satu layar, lengkap dengan **saran** yang bisa langsung kamu lakukan. |
| 🧹 | **`fisio bersih`** | Pindai lalu bersihkan Tong Sampah, thumbnail, cache developer (pip/npm/go…), APT, journal, snap lama, Docker, `node_modules` terlupa, dan Homebrew. **Selalu pratinjau dulu.** |
| 🔌 | **`fisio port`** | "Port 3000 dipakai siapa?" Lihat proses, folder, dan umurnya, lalu hentikan dengan sopan (SIGTERM, baru SIGKILL bila perlu). |
| 🚀 | **`fisio proyek`** | Temukan semua repo dan proyekmu, pilih dengan pencarian *fuzzy*, lalu `cd` atau buka di editor. Proyek yang terakhir dibuka muncul paling atas. |
| 🗂️ | **`fisio rapikan`** | Rapikan `~/Downloads` ke folder Gambar, Dokumen, Installer, dan lainnya. **Bisa di-undo**, bisa dijadwalkan harian. |

**Kenapa fisio?**

- **Aman secara bawaan.** Setiap aksi yang menghapus atau memindahkan file selalu menampilkan rencana dulu, meminta konfirmasi, dan menolak path berbahaya (`/`, `$HOME`, `/usr`, …). File lama dibuang ke Tong Sampah, bukan dihapus permanen.
- **Tanpa dependensi.** Cukup bash ≥ 4 dan perkakas standar Linux (`ps`, `df`, `ss`, `find`). `fzf` opsional untuk pemilih yang lebih enak.
- **Cepat.** `fisio sehat` selesai dalam ±0,7 detik dan membaca `/proc` langsung, tanpa daemon.
- **Berbahasa Indonesia**, dengan alias bahasa Inggris (`health`, `clean`, `project`, `tidy`).
- **Mudah diskrip.** Tersedia keluaran `--json`, mode `--ringkas` untuk status bar, dan kode keluar yang jelas.

## 📦 Instalasi

**Sekali jalan:**

```bash
curl -fsSL https://raw.githubusercontent.com/Raditt10/fisio/main/install.sh | bash
```

**Dari sumber:**

```bash
git clone https://github.com/Raditt10/fisio.git
cd fisio
./install.sh          # atau: make install
```

Pemasang menaruh fisio di `~/.local` (tanpa sudo), memasang pelengkapan bash/zsh serta `man fisio`, lalu menawarkan integrasi shell. Setelah selesai, buka terminal baru dan jalankan:

```bash
fisio doctor   # periksa pemasangan
fisio          # menu interaktif
```

> [!TIP]
> Pasang [`fzf`](https://github.com/junegunn/fzf) (`sudo apt install fzf`) agar pemilih proyek dan menu memakai pencarian *fuzzy* dengan pratinjau.

<details>
<summary><b>Copot pemasangan</b></summary>

```bash
./uninstall.sh            # hapus program, pertahankan konfigurasi
./uninstall.sh --purge    # hapus semuanya, termasuk konfigurasi & riwayat
```
</details>

## 🧭 Penggunaan

### 🩺 `fisio sehat`: pemeriksaan kesehatan

<img src="docs/assets/preview/sehat.png" alt="fisio sehat" width="760">

```bash
fisio sehat                 # laporan lengkap + saran
fisio sehat --pantau 1      # perbarui tiap detik (seperti top, tapi ramah)
fisio sehat --ringkas       # satu baris, cocok untuk i3/polybar/tmux
fisio sehat --json | jq .   # untuk skrip & monitoring
```

Memori per aplikasi dihitung dengan **PSS** (memori bersama dibagi adil), jadi angkanya tidak membengkak seperti RSS untuk aplikasi multi-proses seperti browser. Rasio kompresi zram dan status pelindung OOM (`earlyoom`, `nohang`, `systemd-oomd`) ikut ditampilkan.

<img src="docs/assets/preview/sehat-ringkas.png" alt="fisio sehat --ringkas" width="620">

### 🧹 `fisio bersih`: kosongkan ruang disk

<img src="docs/assets/preview/bersih.png" alt="fisio bersih" width="760">

```bash
fisio bersih                       # pindai → pilih nomor → bersihkan
fisio bersih --uji --detail        # hanya lihat, tanpa menghapus apa pun
fisio bersih --hanya trash,docker -y
fisio bersih --semua               # sertakan target opsional (cache browser)
```

Target bertanda ● dipilih secara bawaan dan ○ bersifat opsional. Target bertanda **sudo** meminta kata sandi sekali di awal. Di akhir, fisio melaporkan ruang yang benar-benar dibebaskan dan perubahan ruang kosong di `/`.

### 🔌 `fisio port`: siapa yang memakai port?

<table><tr>
<td><img src="docs/assets/preview/port.png" alt="fisio port" width="100%"></td>
<td><img src="docs/assets/preview/port-detail.png" alt="fisio port 3000" width="100%"></td>
</tr></table>

```bash
fisio port                  # semua port TCP yang mendengarkan
fisio port node             # saring berdasarkan nama proses/perintah
fisio port 3000             # detail + tawaran menghentikan
fisio port 3000 8080 --matikan -y
npm run dev -- --port $(fisio port --bebas 5173)   # cari port bebas
```

Kolom **AKSES** langsung menunjukkan apakah layanan **terbuka ke jaringan** (`semua`) atau **hanya lokal**.

### 🚀 `fisio proyek` & `fp`: lompat ke proyek

<img src="docs/assets/preview/proyek.png" alt="fisio proyek" width="760">

```bash
fp                 # pilih proyek → langsung cd   (butuh integrasi shell)
fp api             # saring; jika hanya satu yang cocok, langsung masuk
fisio proyek web --buka    # buka di VS Code / $EDITOR
fisio proyek --daftar      # tabel semua proyek
```

fisio mengenali repo git dan proyek Node, Go, Rust, Python, PHP, Java, Ruby, Flutter, Deno, Elixir, C/C++, Docker, dan Make. Atur folder yang dipindai dengan `fisio config edit` (`FISIO_PROJECT_DIRS`).

### 🗂️ `fisio rapikan`: Downloads yang rapi

<img src="docs/assets/preview/rapikan.png" alt="fisio rapikan" width="620">

```bash
fisio rapikan              # lihat rencana → konfirmasi
fisio rapikan --batal      # kembalikan seperti semula
fisio rapikan --lama 60    # file > 60 hari → Tong Sampah
fisio rapikan --jadwal pasang   # rapikan otomatis setiap hari (systemd --user)
```

Unduhan yang belum selesai (`.part`, `.crdownload`), file tersembunyi, subfolder, dan file yang baru berumur kurang dari 2 menit **tidak disentuh**. Nama yang bentrok otomatis menjadi `foto (1).jpg`.

## ⚙️ Konfigurasi

```bash
fisio config          # lihat nilai aktif
fisio config init     # buat ~/.config/fisio/config.sh dari templat
fisio config edit     # buka di $EDITOR
```

```bash
# ~/.config/fisio/config.sh
FISIO_PROJECT_DIRS=("$HOME/projects" "/media/data/kode")
FISIO_EDITOR=code
FISIO_WARN_MEM=90
FISIO_NODE_MODULES_DAYS=45
```

Daftar lengkap variabel ada di [Panduan › Konfigurasi](docs/panduan/konfigurasi.md).

## 🐚 Integrasi shell

Proses anak tidak bisa mengubah folder shell induk. Karena itu, tambahkan baris berikut ke `~/.zshrc` atau `~/.bashrc` (pemasang bisa melakukannya untukmu):

```bash
eval "$(fisio init zsh)"    # atau: fisio init bash
```

Baris ini menambahkan fungsi **`fp`** dan pelengkapan *tab* untuk semua perintah dan opsi.

## 📚 Dokumentasi

- [Panduan lengkap](docs/panduan/README.md): instalasi, setiap perintah, konfigurasi, dan resep otomasi
- [Referensi perintah](docs/panduan/perintah.md)
- [Konfigurasi](docs/panduan/konfigurasi.md)
- [Keamanan & cara kerja](docs/panduan/keamanan.md)
- `man fisio` setelah terpasang

## ❓ FAQ

<details>
<summary><b>Apakah <code>fisio bersih</code> aman?</b></summary>

Ya. fisio hanya menyentuh lokasi cache yang terdefinisi jelas (lihat `fisio bersih --daftar`), selalu menampilkan pratinjau, dan meminta konfirmasi. Penghapusan dijaga oleh `safe_path` yang menolak `/`, `$HOME`, dan folder sistem. Cache browser tidak dipilih secara bawaan.
</details>

<details>
<summary><b>Kenapa beberapa port menampilkan PID "-"?</b></summary>

Proses itu milik pengguna lain atau sistem (mis. `sshd`). Linux hanya mengizinkan melihat detailnya dengan hak root: `sudo fisio port`.
</details>

<details>
<summary><b>Apakah bisa dipakai di macOS?</b></summary>

Belum. fisio membaca `/proc` dan `/sys` langsung, sehingga hanya berjalan di Linux (termasuk WSL2).
</details>

<details>
<summary><b>Bagaimana membatalkan <code>fisio rapikan</code>?</b></summary>

Jalankan `fisio rapikan --batal`. Setiap perapian dicatat di `~/.local/state/fisio/rapikan/`.
</details>

## 🤝 Kontribusi

Kontribusi sangat diterima! Baca [CONTRIBUTING.md](CONTRIBUTING.md), lalu:

```bash
make check     # shellcheck + test suite
make preview   # buat ulang gambar dokumentasi
```

## 📄 Lisensi

[MIT](LICENSE) © 2026 Raditt10

<div align="center">
<sub>Dibuat dengan ❤️ dan banyak <code>bash</code> · <img src="docs/assets/logo.png" width="14" alt=""> fisio</sub>
</div>
