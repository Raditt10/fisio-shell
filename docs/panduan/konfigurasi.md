# 3. Konfigurasi

## Atur letak folder proyek

Tidak perlu menyunting file. Cukup sebutkan di mana proyek kamu berada:

```bash
fisio config project                              # tanya-jawab, Tab untuk melengkapi folder
fisio config project ~/kode /media/data/proyek    # atau langsung dari shell
```

fisio memeriksa setiap folder (yang tidak ada ditolak), menyimpannya, lalu langsung memindai dan menampilkan jumlah proyek yang ditemukan. `fisio config edit` sama dengan `fisio config project`.

## File konfigurasi

Pengaturan lain disimpan sebagai skrip bash biasa di `~/.config/fisio/config.sh` (mengikuti `XDG_CONFIG_HOME`).

```bash
fisio config        # tampilkan nilai yang aktif
fisio config init   # buat dari templat (semua baris dikomentari)
fisio config path   # cetak lokasi file
```

Setiap variabel juga bisa diatur sebagai **variabel lingkungan** untuk satu kali jalan:

```bash
FISIO_WARN_MEM=95 fisio check
FISIO_PROJECT_DIRS="$HOME/kode:/media/data/proyek" fisio project --list   # pisahkan dengan ':'
```

## Referensi

### check

| Variabel | Bawaan | Arti |
|---|---|---|
| `FISIO_WARN_CPU` | `85` | Ambang peringatan CPU (%) |
| `FISIO_WARN_MEM` | `85` | Ambang peringatan RAM (%) |
| `FISIO_WARN_SWAP` | `60` | Ambang peringatan swap (%) |
| `FISIO_WARN_DISK` | `90` | Ambang peringatan disk (%) |
| `FISIO_WARN_TEMP` | `80` | Ambang peringatan suhu CPU (°C) |
| `FISIO_WARN_BATTERY` | `20` | Peringatan baterai rendah (%) |

### clean

| Variabel | Bawaan | Arti |
|---|---|---|
| `FISIO_JOURNAL_KEEP` | `7d` | Log journal yang disisakan (format `--vacuum-time`) |
| `FISIO_NODE_MODULES_DAYS` | `30` | Umur minimum `node_modules` yang dianggap terlupa |

### project

| Variabel | Bawaan | Arti |
|---|---|---|
| `FISIO_PROJECT_DIRS` | `~/projects ~/Projects ~/code ~/dev ~/src ~/work ~/Documents ~/Desktop ~/go/src` | Folder yang dipindai (array bash, atau string dipisah `:`) |
| `FISIO_PROJECT_DEPTH` | `4` | Kedalaman pemindaian |
| `FISIO_EDITOR` | `$VISUAL`/`$EDITOR` | Editor untuk `--open` |

### tidy

| Variabel | Bawaan | Arti |
|---|---|---|
| `FISIO_DOWNLOADS_DIR` | `xdg-user-dir DOWNLOAD` atau `~/Downloads` | Folder yang dirapikan |
| `FISIO_TIDY_MIN_AGE_MIN` | `2` | Lewati file yang lebih muda dari N menit |
| `FISIO_TIDY_OLD_DAYS` | `30` | Bawaan untuk `--old` |

### Tampilan & lokasi

| Variabel | Bawaan | Arti |
|---|---|---|
| `FISIO_COLOR` | `auto` | `auto`, `always`, atau `never` |
| `NO_COLOR` | – | Bila diisi, warna dimatikan ([no-color.org](https://no-color.org)) |
| `FISIO_NO_FZF` | `0` | `1` = jangan pakai fzf, selalu pemilih panah ↑↓ |
| `FISIO_CONFIG_FILE` | `~/.config/fisio/config.sh` | Lokasi konfigurasi |
| `FISIO_STATE_DIR` | `~/.local/state/fisio` | Riwayat proyek & log perapian |
| `FISIO_CACHE_DIR` | `~/.cache/fisio` | Cache daftar proyek |

## Contoh konfigurasi

```bash
# ~/.config/fisio/config.sh

# Proyekku ada di partisi data
FISIO_PROJECT_DIRS=("$HOME/projects" "/media/$USER/Data/projects")
FISIO_PROJECT_DEPTH=3
FISIO_EDITOR="code"

# Laptop 8 GB: beri peringatan lebih awal
FISIO_WARN_MEM=80
FISIO_WARN_SWAP=50

# Simpan log 2 minggu, node_modules dianggap lama setelah 60 hari
FISIO_JOURNAL_KEEP=14d
FISIO_NODE_MODULES_DAYS=60
```
