# 1. Instalasi

## Persyaratan

| | Wajib | Opsional |
|---|---|---|
| Sistem | Linux (termasuk WSL2) | – |
| Shell | bash ≥ 4.0 (untuk menjalankan) | zsh/bash untuk integrasi `fp` |
| Perkakas | `awk`, `ps`, `df`, `du`, `find`, `ss` (iproute2) | `fzf`, `gio`, `docker`, `journalctl`, `snap`, `brew`, `git`, `systemctl` |

Perkakas opsional hanya mengaktifkan fitur tambahan. Jika tidak ada, fitur terkait dilewati dengan sopan. Periksa kapan saja dengan `fisio doctor`.

<img src="../assets/preview/doctor.png" alt="fisio doctor" width="720">

## Cara pasang

### Skrip pemasang (disarankan)

```bash
curl -fsSL https://raw.githubusercontent.com/Raditt10/fisio/main/install.sh | bash
```

### Dari repositori

```bash
git clone https://github.com/Raditt10/fisio.git
cd fisio
./install.sh
```

### Opsi pemasang

| Opsi | Arti |
|---|---|
| `--prefix DIR` | Lokasi pemasangan (bawaan `~/.local`) |
| `--yes` | Tambahkan integrasi shell tanpa bertanya |
| `--no-modify-rc` | Jangan ubah `~/.zshrc` / `~/.bashrc` |

Untuk pemasangan sistem-wide: `sudo ./install.sh --prefix /usr/local --no-modify-rc`.

### Apa saja yang dipasang?

| Berkas | Lokasi |
|---|---|
| Program | `~/.local/share/fisio/` |
| Perintah | `~/.local/bin/fisio` (symlink) |
| Pelengkapan bash | `~/.local/share/bash-completion/completions/fisio` |
| Pelengkapan zsh | `~/.local/share/zsh/site-functions/_fisio` |
| Halaman manual | `~/.local/share/man/man1/fisio.1` |

Data pengguna disimpan sesuai standar XDG:

| Data | Lokasi |
|---|---|
| Konfigurasi | `~/.config/fisio/config.sh` |
| Riwayat proyek & log perapian | `~/.local/state/fisio/` |
| Cache daftar proyek | `~/.cache/fisio/` |

## Memperbarui

Jalankan ulang pemasang. Konfigurasi dan riwayat tidak akan tersentuh:

```bash
curl -fsSL https://raw.githubusercontent.com/Raditt10/fisio/main/install.sh | bash
# atau, dari repo:
git pull && ./install.sh
```

## Mencopot

```bash
./uninstall.sh           # program, pelengkapan, man page, integrasi shell, jadwal
./uninstall.sh --purge   # + konfigurasi, cache & riwayat
```

Sebelum mengubah `~/.zshrc`/`~/.bashrc`, pencopot membuat cadangan `*.fisio-backup`.
