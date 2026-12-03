#!/usr/bin/env bash
# Buat ulang gambar pratinjau dokumentasi di docs/assets/preview/.
#
# Semua perintah dijalankan sungguhan. Agar tidak membocorkan data pribadi,
# proyek, unduhan, dan server demo dibuat di HOME sementara (sandbox).
# Data sistem (CPU, RAM, disk, cache) diambil dari mesin yang menjalankan skrip.
#
# Butuh: python3 + Pillow, font monospace (JetBrains Mono disarankan).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT="$ROOT/docs/assets/preview"
FISIO="$ROOT/bin/fisio"
REAL_HOME=$HOME
SANDBOX=$(mktemp -d)
PIDS=()
cleanup() {
  local p
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
  rm -rf "$SANDBOX"
}
trap cleanup EXIT
mkdir -p "$OUT"

export FISIO_COLOR=always COLUMNS=84 FISIO_HOST_LABEL=laptop FISIO_NO_FZF=1
export HOME="$SANDBOX/home" XDG_STATE_HOME="$SANDBOX/home/.local/state" XDG_CACHE_HOME="$SANDBOX/home/.cache"
export XDG_CONFIG_HOME="$SANDBOX/home/.config"
mkdir -p "$HOME"

# --- Proyek demo ---------------------------------------------------------------
mk_project() { # nama cabang penanda
  local d="$HOME/projects/$1"
  mkdir -p "$d/.git"
  echo "ref: refs/heads/$2" >"$d/.git/HEAD"
  if [[ -n "${3:-}" ]]; then touch "$d/$3"; fi
}
mk_project toko-online main package.json
mk_project api-gateway develop go.mod
mk_project ml-eksperimen main pyproject.toml
mk_project aplikasi-kasir main pubspec.yaml
mk_project sistem-absensi master composer.json
mk_project pemindai-port main Cargo.toml
mk_project blog-pribadi main package.json
mk_project dotfiles main ""
mkdir -p "$HOME/work/klien-a/dashboard-admin/.git"
echo "ref: refs/heads/feat/grafik" >"$HOME/work/klien-a/dashboard-admin/.git/HEAD"
touch "$HOME/work/klien-a/dashboard-admin/package.json"
mkdir -p "$XDG_STATE_HOME/fisio"
printf '%s\t%s\n' "$(date +%s)" "$HOME/projects/toko-online" "$(date +%s)" "$HOME/projects/api-gateway" \
  >"$XDG_STATE_HOME/fisio/proyek-terakhir"

# --- Unduhan demo --------------------------------------------------------------
DL="$HOME/Downloads"
mkdir -p "$DL"
mk_file() { truncate -s "$2" "$DL/$1"; touch -d "$3" "$DL/$1"; }
mk_file "Screenshot 2026-11-28 091522.png" 812K "5 days ago"
mk_file "IMG_20261120_143010.jpg" 3400K "13 days ago"
mk_file "wallpaper-gunung.webp" 2100K "20 days ago"
mk_file "Laporan Keuangan Q3.pdf" 1800K "3 days ago"
mk_file "CV - Final (revisi 2).docx" 220K "40 days ago"
mk_file "data-penjualan.xlsx" 640K "8 days ago"
mk_file "proposal-proyek.pptx" 5200K "2 days ago"
mk_file "code_1.96.0_amd64.deb" 104M "15 days ago"
mk_file "Obsidian-1.7.7.AppImage" 118M "60 days ago"
mk_file "ubuntu-26.04-desktop-amd64.iso" 5800M "75 days ago"
mk_file "dataset-gambar.zip" 480M "33 days ago"
mk_file "backup-db.tar.gz" 96M "9 days ago"
mk_file "rekaman-meeting.mp4" 640M "6 days ago"
mk_file "podcast-ep12.mp3" 54M "11 days ago"
mk_file "config.json" 3K "4 days ago"
mk_file "seed.sql" 88K "4 days ago"
mk_file "Inter-4.1.zip" 21M "25 days ago"
mk_file "JetBrainsMono.ttf" 280K "25 days ago"
mk_file "invoice_8812" 40K "1 day ago"
touch "$DL/film-baru.mkv.part"

render() { # nama judul perintah-yang-ditampilkan
  local name=$1 title=$2 cmd=$3
  python3 "$ROOT/scripts/ansi2png.py" --title "$title" --cmd "$cmd" "$SANDBOX/$name.ansi" "$OUT/$name.png"
  echo "  ✔ $OUT/$name.png"
}

capture() { # nama -- perintah...
  local name=$1; shift
  "$@" >"$SANDBOX/$name.ansi" 2>&1 </dev/null || true
}

echo "Membuat pratinjau…"

capture menu "$FISIO"
render menu "fisio" "fisio"

capture sehat "$FISIO" sehat
render sehat "fisio sehat" "fisio sehat"

capture sehat-ringkas "$FISIO" sehat --ringkas
render sehat-ringkas "fisio sehat --ringkas" "fisio sehat --ringkas"

# bersih memindai HOME asli (mode uji, tidak menghapus apa pun)
capture bersih env HOME="$REAL_HOME" XDG_CACHE_HOME="$REAL_HOME/.cache" "$FISIO" bersih --uji
sed -i 's#'"$REAL_HOME"'#~#g' "$SANDBOX/bersih.ansi"
render bersih "fisio bersih" "fisio bersih --uji"

# Server demo untuk pratinjau port
start_server() { # port bind folder
  mkdir -p "$3"
  (cd "$3" && exec python3 -m http.server "$1" --bind "$2" >/dev/null 2>&1) &
  PIDS+=($!)
}
start_server 3000 0.0.0.0 "$HOME/projects/toko-online"
start_server 5173 127.0.0.1 "$HOME/projects/blog-pribadi"
start_server 8080 127.0.0.1 "$HOME/projects/api-gateway"
sleep 1
capture port "$FISIO" port python
render port "fisio port" "fisio port python"

capture port-detail "$FISIO" port 3000
render port-detail "fisio port 3000" "fisio port 3000"

capture proyek "$FISIO" proyek --daftar
render proyek "fisio proyek" "fisio proyek --daftar"

capture rapikan "$FISIO" rapikan --uji
render rapikan "fisio rapikan" "fisio rapikan --uji"

capture help "$FISIO" --help
render help "fisio --help" "fisio --help"

capture doctor "$FISIO" doctor
sed -i 's#'"$ROOT"'#~/.local/share/fisio#g' "$SANDBOX/doctor.ansi"
render doctor "fisio doctor" "fisio doctor"

echo "Selesai."
