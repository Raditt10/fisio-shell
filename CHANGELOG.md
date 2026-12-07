# Changelog

Semua perubahan penting dicatat di sini. Format mengikuti [Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/), dan proyek ini memakai [Semantic Versioning](https://semver.org/lang/id/).

## [1.1.0] - 2026-12-06

### ⚠ Perubahan yang merusak kompatibilitas
- Perintah, opsi, dan seluruh keluaran CLI (bantuan, menu, pertanyaan, peringatan, galat, judul tabel, saran, pesan JSON, templat konfigurasi) kini berbahasa Inggris. Dokumentasi tetap berbahasa Indonesia.
- Alias Indonesia lama **dihapus** tanpa masa transisi. Perbarui skrip, status bar, dan alias shell-mu:
  - Perintah: `cek`/`sehat` → `check` (alias `health`, `h`), `bersih` → `clean`, `proyek` → `project`, `rapikan` → `tidy`, `pasang` → `install`, `dokter` → `doctor`, `konfigurasi` → `config`, `versi` → `version`, `bantuan` → `help`; `config proyek` → `config project`.
  - `check`: `-r --ringkas` → `-b --brief`, `--pantau` → `--watch`, `--proses` → `--processes`, `--matikan` → `--kill`, `--paksa` → `--force`; jawaban `semua` → `all`.
  - `clean`: `--uji` → `--dry-run`, `--semua` → `--all`, `--hanya` → `--only`, `--lewati` → `--skip`, `--daftar` → `--list`, `--detail` → `--verbose`.
  - `port`: `--matikan` → `--kill`, `--paksa` → `--force`, `--bebas` → `--free`; kolom akses `semua`/`lokal` → `all`/`local`.
  - `project`: `--buka` → `--open`, `--cetak` → `--print`, `--daftar` → `--list`, `--segarkan` → `--refresh`.
  - `tidy`: `--uji` → `--dry-run`, `--folder` → `--dir`, `--batal` → `--undo`, `--lama` → `--old`, `--jadwal pasang|hapus` → `--schedule install|remove`, `--detail` → `--verbose`.
  - `install`: `--daftar` → `--list`, `--uji` → `--dry-run`.
  - Folder kategori `tidy`: Gambar → Images, Video → Videos, Dokumen → Documents, Arsip → Archives, Installer → Installers, Kode → Code, Font → Fonts, Lainnya → Other (Audio tetap). Folder lama yang sudah ada tidak dipindahkan otomatis.

### Ditambahkan
- `fisio install` (alias `i`): pasang aplikasi langsung dari folder Downloads tanpa perintah manual. Pilih installer dari daftar (terbaru di atas), fisio memakai cara yang benar untuk tiap format: `.deb` lewat apt (dependensi ikut), `.rpm` lewat dnf/zypper/alien, `.pkg.tar.zst` lewat pacman, `.flatpakref`/`.flatpak` lewat flatpak, `.snap` lewat snap (`--classic` otomatis bila perlu).
- AppImage dipindah ke `~/Applications`, dibuat bisa dijalankan, dan muncul di menu aplikasi lengkap dengan ikonnya. Memasang versi baru menggantikan entri menu dan membuang versi lama ke Tong Sampah.
- `fisio doctor` memeriksa flatpak dan snap; konfigurasi baru `FISIO_APPIMAGE_DIR`.
- `fisio check --processes [NAMA]`: daftar semua proses dengan PID, pengguna, memori (PSS), CPU, dan perintah.
- `fisio check --kill <PID|NAMA>...` (`-f` untuk SIGKILL): hentikan proses langsung dari terminal, dengan satu konfirmasi.
- Setelah `fisio check` di terminal: ketik nomor aplikasi untuk melihat semua prosesnya, lalu ketik PID atau `all` untuk menghentikannya.
- `fisio config project [FOLDER...]`: sebutkan letak folder proyek lewat tanya-jawab (Tab melengkapi folder) atau langsung dari shell. Folder diperiksa (salah ketik umum seperti lupa `/` di awal atau `/media/Data` tanpa nama pengguna ditebak otomatis), disimpan, lalu proyek langsung dipindai.

### Diubah
- Menu dan pemilih proyek tanpa fzf kini memakai tombol panah: ↑/↓ (atau j/k) untuk memilih, Enter untuk membuka, Esc/q untuk batal. Tidak perlu mengetik nomor lagi. Setelah memilih, menu diringkas menjadi satu baris.
- Setelah `fisio check`, aplikasi yang mau dilihat prosesnya juga dipilih dengan ↑/↓.
- `fisio sehat` berganti nama menjadi `fisio check`.
- `fisio config edit` tidak lagi membuka file konfigurasi di editor; sekarang sama dengan `fisio config project`.
- Logo baru: monogram "fi" yang minimalis dengan warna teal ke hijau khas fisio. Banner dan gambar pratinjau diperbarui.

### Diperbaiki
- Baterai: saat charger terpasang tapi firmware menahan pengisian (hampir penuh), status kini "charger connected · full" atau "charge held", bukan "not charging".
- CPU: jumlah inti kini inti fisik (mis. 8 cores/16 threads, bukan "16 cores"), dan nama model CPU ikut tampil. JSON: `cpu.cores` = inti fisik, `cpu.threads` baru.

## [1.0.1] - 2026-12-03

### Diperbaiki
- Menu interaktif tidak lagi langsung tertutup setelah satu perintah: sekarang kembali ke menu (Enter) atau keluar (`q` / pilihan **keluar**). Error, `exit`, dan Ctrl+C di dalam perintah hanya menghentikan perintah itu.

### Diubah
- Tagline menjadi "Rawat sistem Linux kamu dari terminal".

## [1.0.0] - 2026-12-03

### Ditambahkan
- `fisio sehat`: CPU, RAM, swap/zram, suhu, baterai, disk, aplikasi terberat (PSS), saran otomatis, mode `--pantau`, `--ringkas`, `--json`.
- `fisio bersih`: 10 target (Tong Sampah, thumbnail, cache developer, APT, journal, snap, Docker, node_modules, Homebrew, browser) dengan pratinjau, pemilihan nomor, dan laporan ruang yang dibebaskan.
- `fisio port`: daftar port + akses jaringan, filter nama, detail proses, penghentian SIGTERM→SIGKILL, `--bebas`.
- `fisio proyek` + fungsi shell `fp`: deteksi 15+ jenis proyek, pencarian fuzzy (fzf) atau menu bernomor, riwayat ★, buka di editor.
- `fisio rapikan`: 9 kategori, penanganan bentrok nama, `--batal`, `--lama` ke Tong Sampah, jadwal systemd harian.
- Menu interaktif, `doctor`, `config`, `init`, pelengkapan bash & zsh, man page, pemasang/pencopot, test suite, CI.

[1.1.0]: https://github.com/Raditt10/fisio/releases/tag/v1.1.0
[1.0.1]: https://github.com/Raditt10/fisio/releases/tag/v1.0.1
[1.0.0]: https://github.com/Raditt10/fisio/releases/tag/v1.0.0
