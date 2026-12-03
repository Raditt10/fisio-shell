#!/usr/bin/env bash
# Test suite fisio — tanpa dependensi (cukup bash).
#   bash tests/run.sh            jalankan semua
#   bash tests/run.sh rapikan    jalankan test yang namanya mengandung "rapikan"
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
FISIO="$ROOT/bin/fisio"
FILTER=${1:-}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/home/.config" XDG_STATE_HOME="$TMP/home/.local/state"
export XDG_CACHE_HOME="$TMP/home/.cache" XDG_DATA_HOME="$TMP/home/.local/share"
export FISIO_COLOR=never NO_COLOR=1 FISIO_NO_FZF=1
mkdir -p "$HOME"

# Muat pustaka untuk unit test
# shellcheck source=../lib/core.sh
source "$ROOT/lib/core.sh"
# shellcheck source=../lib/ui.sh
source "$ROOT/lib/ui.sh"
# shellcheck source=../lib/config.sh
source "$ROOT/lib/config.sh"
for f in "$ROOT"/lib/commands/*.sh; do
  # shellcheck source=/dev/null
  source "$f"
done
fisio::init_colors
fisio::config::defaults

PASS=0 FAIL=0 CURRENT=""
G=$'\e[32m' R=$'\e[31m' D=$'\e[2m' N=$'\e[0m'
[[ -t 1 ]] || { G='' R='' D='' N=''; }

fail() { printf '    %s✘ %s%s\n' "$R" "$*" "$N"; FAIL=$((FAIL + 1)); TEST_OK=0; }
eq() { [[ "$1" == "$2" ]] || fail "${3:-nilai} — diharapkan '$2', didapat '$1'"; }
contains() { [[ "$1" == *"$2"* ]] || fail "${3:-teks} — tidak mengandung '$2'"; }
ok_() { "$@" || fail "perintah gagal: $*"; }
not_() { ! "$@" || fail "perintah seharusnya gagal: $*"; }

run_test() {
  local name=$1
  [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return
  TEST_OK=1
  "$name"
  if (( TEST_OK )); then printf '  %s✔%s %s\n' "$G" "$N" "${name#test_}"; PASS=$((PASS + 1)); else printf '  %s✘%s %s\n' "$R" "$N" "${name#test_}"; fi
}

# ---------------------------------------------------------------------------
# core
# ---------------------------------------------------------------------------

test_core_human_bytes() {
  eq "$(fisio::human_bytes 0)" "0 B"
  eq "$(fisio::human_bytes 1023)" "1023 B"
  eq "$(fisio::human_bytes 1536)" "1.5 KB"
  eq "$(fisio::human_bytes 1073741824)" "1.0 GB"
  eq "$(fisio::human_bytes 157286400)" "150 MB"
}

test_core_percent_duration() {
  eq "$(fisio::percent 1 4)" 25
  eq "$(fisio::percent 5 0)" 0
  eq "$(fisio::duration 30)" "30s"
  eq "$(fisio::duration 3720)" "1h 2m"
  eq "$(fisio::duration 90000)" "1d 1h"
}

test_core_safe_path() {
  not_ fisio::safe_path /
  not_ fisio::safe_path ""
  not_ fisio::safe_path "$HOME"
  not_ fisio::safe_path "$HOME/"
  not_ fisio::safe_path relatif/path
  not_ fisio::safe_path /usr
  ok_ fisio::safe_path "$HOME/.cache/thumbnails"
}

test_core_trash_fallback() {
  local f="$TMP/hapusaku.txt"
  echo x >"$f"
  PATH=/usr/bin:/bin fisio::has gio && return 0 # gio ada: dilewati
  fisio::trash "$f"
  [[ ! -e "$f" ]] || fail "file masih ada"
  [[ -f "$XDG_DATA_HOME/Trash/files/hapusaku.txt" ]] || fail "tidak ada di Trash"
  [[ -f "$XDG_DATA_HOME/Trash/info/hapusaku.txt.trashinfo" ]] || fail "trashinfo tidak dibuat"
}

test_ui_bar() {
  eq "$(fisio::ui::bar 50 10)" "█████░░░░░"
  eq "$(fisio::ui::bar 0 4)" "░░░░"
  eq "$(fisio::ui::bar 150 4)" "████"
}

# ---------------------------------------------------------------------------
# sehat
# ---------------------------------------------------------------------------

test_sehat_brief() {
  local out
  out=$("$FISIO" sehat --ringkas)
  [[ "$out" =~ ^CPU\ [0-9]+%\ ·\ RAM\ [0-9]+% ]] || fail "format ringkas: '$out'"
}

test_sehat_json() {
  local out
  out=$("$FISIO" sehat --json)
  contains "$out" '"memory"'
  contains "$out" '"top_apps"'
  if command -v python3 >/dev/null; then
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert 0 <= d["memory"]["percent"] <= 100' <<<"$out" ||
      fail "JSON tidak valid"
  fi
}

test_sehat_full() {
  local out
  out=$("$FISIO" sehat)
  contains "$out" "CPU"
  contains "$out" "RAM"
  contains "$out" "SARAN"
}

# ---------------------------------------------------------------------------
# bersih
# ---------------------------------------------------------------------------

test_bersih_parse_size() {
  eq "$(printf '1.5GB\n500MB\n0B\n' | fisio::bersih::_parse_size)" 2000000000
  eq "$(printf '2KiB\n' | fisio::bersih::_parse_size)" 2048
}

test_bersih_dry_run_does_not_delete() {
  mkdir -p "$XDG_CACHE_HOME/thumbnails/normal" "$XDG_DATA_HOME/Trash/files"
  head -c 4096 /dev/zero >"$XDG_CACHE_HOME/thumbnails/normal/a.png"
  local out
  out=$("$FISIO" bersih --uji --hanya thumbnails 2>&1)
  contains "$out" "Thumbnail"
  [[ -f "$XDG_CACHE_HOME/thumbnails/normal/a.png" ]] || fail "mode uji menghapus file!"
}

test_bersih_clean_thumbnails() {
  mkdir -p "$XDG_CACHE_HOME/thumbnails/normal"
  head -c 4096 /dev/zero >"$XDG_CACHE_HOME/thumbnails/normal/b.png"
  "$FISIO" -y bersih --hanya thumbnails >/dev/null 2>&1
  [[ ! -e "$XDG_CACHE_HOME/thumbnails/normal" ]] || fail "thumbnail tidak dibersihkan"
  [[ -d "$XDG_CACHE_HOME/thumbnails" ]] || fail "folder thumbnails ikut terhapus"
}

test_bersih_node_modules() {
  local p="$HOME/projects/lama"
  mkdir -p "$p/node_modules/x" "$HOME/projects/baru/node_modules"
  touch -d '60 days ago' "$p/node_modules"
  FISIO_PROJECT_DIRS=("$HOME/projects")
  local -a found=()
  mapfile -t found < <(fisio::bersih::_node_modules)
  eq "${#found[@]}" 1 "jumlah node_modules lama"
  eq "${found[0]:-}" "$p/node_modules"
}

# ---------------------------------------------------------------------------
# port
# ---------------------------------------------------------------------------

test_port_scope() {
  eq "$(fisio::port::_scope '0.0.0.0')" semua
  eq "$(fisio::port::_scope '127.0.0.1,[::1]')" lokal
  eq "$(fisio::port::_scope '[::]')" semua
  eq "$(fisio::port::_scope '192.168.1.5')" 192.168.1.5
}

test_port_invalid() {
  local rc=0
  "$FISIO" port 99999 >/dev/null 2>&1 || rc=$?
  eq "$rc" 2 "kode keluar port tidak valid"
}

test_port_free_and_kill() {
  command -v python3 >/dev/null && command -v ss >/dev/null || return 0
  local port
  port=$("$FISIO" port --bebas 47100)
  [[ "$port" =~ ^[0-9]+$ ]] || { fail "port bebas: '$port'"; return; }
  python3 -m http.server "$port" --bind 127.0.0.1 >/dev/null 2>&1 &
  local pid=$! i
  for i in {1..30}; do [[ -n "$(ss -H -ltn "sport = :$port")" ]] && break; sleep 0.1; done
  local out
  out=$("$FISIO" port "$port" 2>&1 </dev/null)
  contains "$out" "python"
  contains "$out" "lokal"
  "$FISIO" -y port "$port" --matikan >/dev/null 2>&1
  sleep 0.3
  if kill -0 "$pid" 2>/dev/null; then fail "proses tidak dihentikan"; kill "$pid"; fi
}

# ---------------------------------------------------------------------------
# proyek
# ---------------------------------------------------------------------------

test_proyek_scan() {
  local r="$TMP/kode"
  mkdir -p "$r/web/.git" "$r/web/packages/ui" "$r/api" "$r/grup/cli/.git" "$r/.tersembunyi/x/.git" \
    "$r/web/node_modules/dep" "$r/bukan-proyek"
  touch "$r/web/packages/ui/package.json" "$r/api/go.mod" "$r/web/node_modules/dep/package.json"
  FISIO_PROJECT_DIRS=("$r") FISIO_PROJECT_DEPTH=4
  local out
  out=$(fisio::proyek::scan)
  eq "$out" "$r/api"$'\n'"$r/grup/cli"$'\n'"$r/web" "hasil pindai"
  eq "$(fisio::proyek::type "$r/api")" Go
  eq "$(fisio::proyek::type "$r/web")" Git
}

test_proyek_print_query() {
  local r="$TMP/kode2"
  mkdir -p "$r/toko-online/.git" "$r/blog/.git"
  echo "ref: refs/heads/main" >"$r/toko-online/.git/HEAD"
  local out
  out=$(FISIO_PROJECT_DIRS="$r" "$FISIO" proyek --cetak toko)
  eq "$out" "$r/toko-online"
  eq "$(fisio::proyek::branch "$r/toko-online")" main
}

# ---------------------------------------------------------------------------
# rapikan
# ---------------------------------------------------------------------------

test_rapikan_category() {
  eq "$(fisio::rapikan::category foto.JPG)" Gambar
  eq "$(fisio::rapikan::category data.tar.gz)" Arsip
  eq "$(fisio::rapikan::category app.AppImage)" Installer
  eq "$(fisio::rapikan::category laporan.pdf)" Dokumen
  eq "$(fisio::rapikan::category Makefile)" Lainnya
  eq "$(fisio::rapikan::category skrip.py)" Kode
}

test_rapikan_unique_dest() {
  local d="$TMP/u"
  mkdir -p "$d"
  touch "$d/a.pdf" "$d/a (1).pdf"
  eq "$(fisio::rapikan::unique_dest "$d" a.pdf)" "$d/a (2).pdf"
  eq "$(fisio::rapikan::unique_dest "$d" b.pdf "$d/b.pdf")" "$d/b (1).pdf"
  eq "$(fisio::rapikan::unique_dest "$d" baru.txt)" "$d/baru.txt"
}

test_rapikan_apply_and_undo() {
  local d="$TMP/unduhan"
  mkdir -p "$d/Gambar" "$d/folder-saya"
  (cd "$d" && touch -d '1 day ago' foto.png "surat penting.pdf" setup.deb lagu.mp3 .tersembunyi unduh.part)
  touch -d '1 day ago' "$d/Gambar/foto.png"
  touch "$d/baru-saja.zip"
  "$FISIO" -y rapikan --folder "$d" >/dev/null 2>&1
  [[ -f "$d/Gambar/foto (1).png" ]] || fail "bentrok nama tidak ditangani"
  [[ -f "$d/Dokumen/surat penting.pdf" ]] || fail "pdf tidak dipindah"
  [[ -f "$d/Installer/setup.deb" ]] || fail "deb tidak dipindah"
  [[ -f "$d/.tersembunyi" ]] || fail "file tersembunyi dipindah"
  [[ -f "$d/unduh.part" ]] || fail "unduhan belum selesai dipindah"
  [[ -f "$d/baru-saja.zip" ]] || fail "file baru dipindah"
  [[ -d "$d/folder-saya" ]] || fail "folder ikut dipindah"

  "$FISIO" -y rapikan --batal >/dev/null 2>&1
  [[ -f "$d/foto.png" && -f "$d/surat penting.pdf" && -f "$d/setup.deb" && -f "$d/lagu.mp3" ]] ||
    fail "batal tidak mengembalikan file"
  [[ ! -d "$d/Dokumen" ]] || fail "folder kategori kosong tidak dihapus"
  [[ -f "$d/Gambar/foto.png" ]] || fail "file asli di Gambar hilang"
}

test_rapikan_refuses_home() {
  local rc=0
  "$FISIO" -y rapikan --folder "$HOME" >/dev/null 2>&1 || rc=$?
  [[ "$rc" != 0 ]] || fail "seharusnya menolak merapikan \$HOME"
}

# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

test_cli_basics() {
  contains "$("$FISIO" --version)" "fisio "
  contains "$("$FISIO" --help)" "PERINTAH"
  local rc=0
  "$FISIO" tidakada >/dev/null 2>&1 || rc=$?
  eq "$rc" 2 "kode keluar perintah tak dikenal"
  local c
  for c in sehat bersih port proyek rapikan; do
    contains "$("$FISIO" "$c" --help)" "PENGGUNAAN" "bantuan $c"
  done
}

test_cli_init_scripts() {
  "$FISIO" init bash | bash -n || fail "init bash tidak valid"
  if command -v zsh >/dev/null; then "$FISIO" init zsh | zsh -n || fail "init zsh tidak valid"; fi
  contains "$("$FISIO" init zsh)" "fp()"
}

test_cli_config_init() {
  "$FISIO" -y config init >/dev/null 2>&1
  [[ -f "$XDG_CONFIG_HOME/fisio/config.sh" ]] || fail "config tidak dibuat"
  bash -n "$XDG_CONFIG_HOME/fisio/config.sh" || fail "templat config tidak valid"
}

test_cli_menu_non_tty() {
  contains "$("$FISIO" </dev/null)" "sehat"
}

# ---------------------------------------------------------------------------

printf '\n  fisio test suite\n\n'
mapfile -t TESTS < <(declare -F | awk '{print $3}' | grep '^test_')
for t in "${TESTS[@]}"; do run_test "$t"; done
printf '\n  %s%d lulus%s' "$G" "$PASS" "$N"
(( FAIL )) && printf ' · %s%d gagal%s' "$R" "$FAIL" "$N"
printf '\n\n'
(( FAIL == 0 ))
