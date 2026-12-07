<div align="center">
<img src="../assets/logo.png" width="96" alt="fisio">

# Panduan fisio

</div>

Selamat datang di dokumentasi lengkap **fisio**, alat perawatan sistem Linux dari terminal.

| Bab | Isi |
|---|---|
| [1. Instalasi](instalasi.md) | Persyaratan, cara pasang, memperbarui, dan mencopot |
| [2. Referensi perintah](perintah.md) | Semua perintah, opsi, contoh, dan kode keluar |
| [3. Konfigurasi](konfigurasi.md) | Semua variabel `FISIO_*` beserta nilai bawaannya |
| [4. Otomasi & integrasi](otomasi.md) | Status bar, JSON, jadwal, dan alias |
| [5. Keamanan & cara kerja](keamanan.md) | Apa yang disentuh fisio dan bagaimana ia menjaga datamu |

## Mulai cepat

```bash
curl -fsSL https://raw.githubusercontent.com/Raditt10/fisio/main/install.sh | bash
fisio doctor      # pastikan semuanya siap
fisio             # menu interaktif
```

<img src="../assets/preview/help.png" alt="fisio --help" width="760">

## Struktur proyek

```
fisio/
├── bin/fisio                 # titik masuk
├── lib/
│   ├── core.sh               # warna, log, format angka, penghapusan aman
│   ├── ui.sh                 # logo, judul, bar, pemilih (fzf/panah ↑↓)
│   ├── config.sh             # nilai bawaan & pemuatan konfigurasi
│   └── commands/
│       ├── _main.sh          # dispatcher, menu, doctor, config, init
│       ├── check.sh
│       ├── clean.sh
│       ├── port.sh
│       ├── project.sh
│       ├── tidy.sh
│       └── install.sh
├── completions/              # pelengkapan bash & zsh
├── docs/                     # dokumentasi, man page, logo & pratinjau
├── scripts/                  # pembuat gambar pratinjau
├── tests/run.sh              # test suite tanpa dependensi
├── install.sh · uninstall.sh · Makefile
