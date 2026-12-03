# Changelog

Semua perubahan penting dicatat di sini. Format mengikuti [Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/), dan proyek ini memakai [Semantic Versioning](https://semver.org/lang/id/).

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

[1.0.1]: https://github.com/Raditt10/fisio/releases/tag/v1.0.1
[1.0.0]: https://github.com/Raditt10/fisio/releases/tag/v1.0.0
