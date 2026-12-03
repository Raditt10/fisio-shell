# shellcheck shell=bash
# fisio — inti: warna, log, utilitas umum.
# File ini di-source oleh bin/fisio; jangan dijalankan langsung.

FISIO_VERSION="1.0.0"

FISIO_CONFIG_DIR="${FISIO_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/fisio}"
FISIO_STATE_DIR="${FISIO_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/fisio}"
FISIO_CACHE_DIR="${FISIO_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fisio}"
FISIO_CONFIG_FILE="${FISIO_CONFIG_FILE:-$FISIO_CONFIG_DIR/config.sh}"

# ---------------------------------------------------------------------------
# Warna
# ---------------------------------------------------------------------------

fisio::use_color() {
  case "${FISIO_COLOR:-auto}" in
    always) return 0 ;;
    never) return 1 ;;
  esac
  [[ -z "${NO_COLOR:-}" && -t 1 ]]
}

fisio::init_colors() {
  if fisio::use_color; then
    C_RESET=$'\e[0m' C_BOLD=$'\e[1m' C_DIM=$'\e[2m' C_ITALIC=$'\e[3m'
    C_TEAL=$'\e[38;5;43m' C_GREEN=$'\e[38;5;78m' C_YELLOW=$'\e[38;5;221m'
    C_RED=$'\e[38;5;203m' C_BLUE=$'\e[38;5;75m' C_MAGENTA=$'\e[38;5;176m'
    C_GRAY=$'\e[38;5;244m' C_WHITE=$'\e[38;5;255m' C_ORANGE=$'\e[38;5;215m'
  else
    C_RESET='' C_BOLD='' C_DIM='' C_ITALIC=''
    C_TEAL='' C_GREEN='' C_YELLOW='' C_RED='' C_BLUE='' C_MAGENTA=''
    C_GRAY='' C_WHITE='' C_ORANGE=''
  fi
}

# ---------------------------------------------------------------------------
# Log & pesan (semua ke stderr agar stdout tetap bersih untuk data)
# ---------------------------------------------------------------------------

fisio::info()    { printf '  %s›%s %s\n' "$C_BLUE" "$C_RESET" "$*" >&2; }
fisio::ok()      { printf '  %s✔%s %s\n' "$C_GREEN" "$C_RESET" "$*" >&2; }
fisio::warn()    { printf '  %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
fisio::error()   { printf '  %s✘%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
fisio::die()     { fisio::error "$*"; exit 1; }
fisio::hint()    { printf '  %s%s%s\n' "$C_GRAY" "$*" "$C_RESET" >&2; }

fisio::has() { command -v "$1" >/dev/null 2>&1; }

fisio::is_tty() { [[ -t 0 && -t 2 ]]; }

# ---------------------------------------------------------------------------
# Format angka
# ---------------------------------------------------------------------------

# fisio::human_bytes <bytes>  →  "1.4 GB"
fisio::human_bytes() {
  awk -v b="${1:-0}" 'BEGIN {
    split("B KB MB GB TB PB", u, " "); i = 1
    while (b >= 1024 && i < 6) { b /= 1024; i++ }
    if (i == 1) printf "%d %s", b, u[i]
    else if (b >= 100) printf "%.0f %s", b, u[i]
    else printf "%.1f %s", b, u[i]
  }'
}

# fisio::percent <part> <total>  →  bilangan bulat 0-100
fisio::percent() {
  local part=${1:-0} total=${2:-0}
  (( total > 0 )) || { echo 0; return; }
  echo $(( (part * 100 + total / 2) / total ))
}

# fisio::duration <detik>  →  "3h 12m"
fisio::duration() {
  local s=${1:-0} d h m
  d=$((s / 86400)) h=$((s % 86400 / 3600)) m=$((s % 3600 / 60))
  if (( s < 60 )); then printf '%ds' "$s"
  elif (( d > 0 )); then printf '%dd %dh' "$d" "$h"
  elif (( h > 0 )); then printf '%dh %dm' "$h" "$m"
  else printf '%dm' "$m"
  fi
}

# fisio::level_color <nilai> <kuning> <merah>  →  kode warna
fisio::level_color() {
  local v=$1 warn=$2 crit=$3
  if (( v >= crit )); then printf '%s' "$C_RED"
  elif (( v >= warn )); then printf '%s' "$C_YELLOW"
  else printf '%s' "$C_GREEN"
  fi
}

# ---------------------------------------------------------------------------
# Konfirmasi
# ---------------------------------------------------------------------------

# fisio::confirm "Pertanyaan?" [default y|n]
fisio::confirm() {
  local prompt=$1 def=${2:-n} hint reply
  [[ "${FISIO_YES:-0}" == 1 ]] && return 0
  if ! fisio::is_tty; then
    [[ "$def" == y ]]
    return
  fi
  [[ "$def" == y ]] && hint="Y/n" || hint="y/N"
  printf '%s?%s %s %s[%s]%s ' "$C_MAGENTA" "$C_RESET" "$prompt" "$C_GRAY" "$hint" "$C_RESET" >&2
  read -r reply </dev/tty || reply=""
  reply=${reply:-$def}
  [[ "$reply" =~ ^[YyJj] ]]
}

# ---------------------------------------------------------------------------
# Keamanan penghapusan
# ---------------------------------------------------------------------------

# Menolak path kosong, root, atau $HOME itu sendiri.
fisio::safe_path() {
  local p=$1
  [[ -n "$p" && "$p" == /* ]] || return 1
  p=${p%/}
  case "$p" in
    "" | / | /home | /root | /usr | /etc | /var | /bin | /lib | /opt | "$HOME") return 1 ;;
  esac
  return 0
}

fisio::safe_rm() {
  local p
  for p in "$@"; do
    fisio::safe_path "$p" || { fisio::error "Menolak menghapus path berbahaya: '$p'"; return 1; }
    rm -rf -- "$p"
  done
}

# Pindahkan ke Tong Sampah (bisa dipulihkan). Pakai gio bila tersedia,
# jika tidak, ikuti spesifikasi freedesktop secara manual.
fisio::trash() {
  local f base dest info n
  local tdir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash"
  for f in "$@"; do
    [[ -e "$f" || -L "$f" ]] || continue
    if fisio::has gio && gio trash -- "$f" 2>/dev/null; then continue; fi
    mkdir -p "$tdir/files" "$tdir/info"
    base=$(basename -- "$f") dest=$base n=1
    while [[ -e "$tdir/files/$dest" ]]; do dest="$base.$n"; n=$((n + 1)); done
    info="$tdir/info/$dest.trashinfo"
    printf '[Trash Info]\nPath=%s\nDeletionDate=%s\n' \
      "$(realpath -- "$f")" "$(date +%Y-%m-%dT%H:%M:%S)" >"$info"
    mv -- "$f" "$tdir/files/$dest"
  done
}

# ---------------------------------------------------------------------------
# Lain-lain
# ---------------------------------------------------------------------------

# Ukuran folder dalam byte (0 bila tidak ada). Kesalahan izin diabaikan.
fisio::du_bytes() {
  local total=0 s p
  for p in "$@"; do
    [[ -e "$p" ]] || continue
    s=$(du -sb -- "$p" 2>/dev/null | awk '{print $1}')
    total=$((total + ${s:-0}))
  done
  echo "$total"
}

fisio::hostname() {
  if [[ -n "${FISIO_HOST_LABEL:-}" ]]; then echo "$FISIO_HOST_LABEL"; return; fi
  cat /proc/sys/kernel/hostname 2>/dev/null || uname -n
}

fisio::ensure_dirs() {
  mkdir -p "$FISIO_STATE_DIR" "$FISIO_CACHE_DIR" 2>/dev/null || true
}

# Lebar terminal, dibatasi agar tampilan tetap rapi.
fisio::term_width() {
  local w=${COLUMNS:-}
  [[ -z "$w" ]] && w=$(tput cols 2>/dev/null || echo 80)
  (( w > 100 )) && w=100
  (( w < 60 )) && w=60
  echo "$w"
}

# Hilangkan kode ANSI untuk menghitung panjang teks.
fisio::strip_ansi() { sed -E 's/\x1b\[[0-9;]*m//g'; }
