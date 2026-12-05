# Changelog

Semua perubahan penting dicatat di sini. Format mengikuti [Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/), dan proyek ini memakai [Semantic Versioning](https://semver.org/lang/id/).

## [Belum dirilis]

### Diubah
- Menu dan pemilih proyek tanpa fzf kini memakai tombol panah: ↑/↓ (atau j/k) untuk memilih, Enter untuk membuka, Esc/q untuk batal. Tidak perlu mengetik nomor lagi. Setelah memilih, menu diringkas menjadi satu baris.
- Setelah `fisio cek`, aplikasi yang mau dilihat prosesnya juga dipilih dengan ↑/↓.

## [1.1.0] - 2026-12-06

### Diubah
- `fisio sehat` berganti nama menjadi `fisio cek` (alias `check`). Nama lama `sehat` masih berjalan, jadi status bar dan alias lama tidak rusak.
- `fisio config edit` tidak lagi membuka file konfigurasi di editor; sekarang sama dengan `fisio config proyek`.
- Logo baru: monogram "fi" yang minimalis dengan warna teal ke hijau khas fisio. Banner dan gambar pratinjau diperbarui.

### Ditambahkan
- `fisio cek --proses [NAMA]`: daftar semua proses dengan PID, pengguna, memori (PSS), CPU, dan perintah.
- `fisio cek --matikan <PID|NAMA>...` (`-f` untuk SIGKILL): hentikan proses langsung dari terminal, dengan satu konfirmasi.
- Setelah `fisio cek` di terminal: ketik nomor aplikasi untuk melihat semua prosesnya, lalu ketik PID atau `semua` untuk menghentikannya.
- `fisio config proyek [FOLDER...]`: sebutkan letak folder proyek lewat tanya-jawab (Tab melengkapi folder) atau langsung dari shell. Folder diperiksa (salah ketik umum seperti lupa `/` di awal atau `/media/Data` tanpa nama pengguna ditebak otomatis), disimpan, lalu proyek langsung dipindai.

### Diperbaiki
- Baterai: saat charger terpasang tapi firmware menahan pengisian (hampir penuh), status kini "charger terpasang · penuh" atau "pengisian ditahan", bukan "tidak mengisi".
- CPU: jumlah inti kini inti fisik (mis. 8 inti/16 utas, bukan "16 inti"), dan nama model CPU ikut tampil. JSON: `cpu.cores` = inti fisik, `cpu.threads` baru.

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
