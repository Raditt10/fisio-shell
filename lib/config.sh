# shellcheck shell=bash
# fisio — nilai bawaan dan pemuatan konfigurasi pengguna.
# shellcheck disable=SC2034  # variabel dipakai oleh modul lain

fisio::config::defaults() {
  # --- sehat ---
  : "${FISIO_WARN_CPU:=85}"
  : "${FISIO_WARN_MEM:=85}"
  : "${FISIO_WARN_SWAP:=60}"
  : "${FISIO_WARN_DISK:=90}"
  : "${FISIO_WARN_TEMP:=80}"
  : "${FISIO_WARN_BATTERY:=20}"

  # --- bersih ---
  : "${FISIO_JOURNAL_KEEP:=7d}"
  : "${FISIO_NODE_MODULES_DAYS:=30}"

  # --- proyek ---
  if [[ -z "${FISIO_PROJECT_DIRS+x}" ]]; then
    FISIO_PROJECT_DIRS=(
      "$HOME/projects" "$HOME/Projects" "$HOME/code" "$HOME/dev"
      "$HOME/src" "$HOME/work" "$HOME/Documents" "$HOME/Desktop" "$HOME/go/src"
    )
  elif [[ "$(declare -p FISIO_PROJECT_DIRS 2>/dev/null)" != "declare -a"* ]]; then
    # Dukung bentuk string dari variabel lingkungan: "dir1:dir2"
    # shellcheck disable=SC2128
    local _dirs=$FISIO_PROJECT_DIRS
    IFS=: read -r -a FISIO_PROJECT_DIRS <<<"$_dirs"
  fi
  : "${FISIO_PROJECT_DEPTH:=4}"
  : "${FISIO_EDITOR:=${VISUAL:-${EDITOR:-}}}"

  # --- rapikan ---
  : "${FISIO_DOWNLOADS_DIR:=$(fisio::config::downloads_dir)}"
  : "${FISIO_TIDY_MIN_AGE_MIN:=2}"
  : "${FISIO_TIDY_OLD_DAYS:=30}"
}

fisio::config::downloads_dir() {
  local d=""
  if fisio::has xdg-user-dir; then d=$(xdg-user-dir DOWNLOAD 2>/dev/null); fi
  [[ -n "$d" && "$d" != "$HOME" && -d "$d" ]] || d="$HOME/Downloads"
  printf '%s' "$d"
}

fisio::config::load() {
  if [[ -f "$FISIO_CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$FISIO_CONFIG_FILE"
  fi
  fisio::config::defaults
}

fisio::config::template() {
  cat <<'EOF'
# Konfigurasi fisio — file ini di-source sebagai skrip bash.
# Hapus tanda '#' untuk mengubah nilai bawaan.

# ── sehat ──────────────────────────────────────────────────────────────
# Ambang batas peringatan (persen / °C)
# FISIO_WARN_CPU=85
# FISIO_WARN_MEM=85
# FISIO_WARN_SWAP=60
# FISIO_WARN_DISK=90
# FISIO_WARN_TEMP=80
# FISIO_WARN_BATTERY=20

# ── bersih ─────────────────────────────────────────────────────────────
# Simpan log journal selama ini (format journalctl --vacuum-time)
# FISIO_JOURNAL_KEEP=7d
# node_modules yang tidak disentuh selama N hari dianggap terlupa
# FISIO_NODE_MODULES_DAYS=30

# ── proyek ─────────────────────────────────────────────────────────────
# Folder yang dipindai untuk mencari proyek
# FISIO_PROJECT_DIRS=("$HOME/projects" "$HOME/code" "$HOME/go/src")
# Kedalaman pemindaian
# FISIO_PROJECT_DEPTH=4
# Editor untuk `fisio proyek --buka` (bawaan: $VISUAL / $EDITOR / code)
# FISIO_EDITOR=code

# ── rapikan ────────────────────────────────────────────────────────────
# Folder yang dirapikan
# FISIO_DOWNLOADS_DIR="$HOME/Downloads"
# Lewati file yang lebih muda dari N menit (mungkin masih diunduh)
# FISIO_TIDY_MIN_AGE_MIN=2
# Batas umur file "lama" untuk `fisio rapikan --lama`
# FISIO_TIDY_OLD_DAYS=30
EOF
}
