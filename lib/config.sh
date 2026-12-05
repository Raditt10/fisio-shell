# shellcheck shell=bash
# fisio — nilai bawaan dan pemuatan konfigurasi pengguna.
# shellcheck disable=SC2034  # variabel dipakai oleh modul lain

fisio::config::defaults() {
  # --- cek ---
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

# ── cek ────────────────────────────────────────────────────────────────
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
# Folder yang dipindai untuk mencari proyek. Paling mudah: fisio config proyek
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

# ---------------------------------------------------------------------------
# Folder proyek: diatur lewat tanya-jawab, bukan dengan menyunting file.
# ---------------------------------------------------------------------------

# "~/kode", "kode/", "My\ Projects" → path absolut tanpa garis miring di akhir.
fisio::config::_abs() {
  local d=$1
  d=${d#[\"\']} d=${d%[\"\']}  # kutip dari tempelan
  d=${d//\\ / }                # spasi yang di-escape oleh Tab
  # shellcheck disable=SC2088  # "~" harfiah dari ketikan pengguna
  [[ "$d" == "~" || "$d" == "~/"* ]] && d="$HOME${d:1}"
  realpath -m -- "$d"
}

# Folder yang diketik tidak ada: tebak maksudnya, cetak path yang ada atau gagal.
#   "media/radit/Data/p" → "/media/radit/Data/p"   (lupa garis miring di awal)
#   "/media/Data/p"      → "/media/radit/Data/p"   (satu folder terlewat, mis. nama pengguna)
fisio::config::_resolve_dir() {
  local in=$1 d cur="" part
  local -a parts m
  d=$(fisio::config::_abs "$in")
  [[ -d "$d" ]] && { printf '%s' "$d"; return 0; }
  [[ "$in" != [/~.]* && -d "/$in" ]] && { realpath -m -- "/$in"; return 0; }
  IFS=/ read -r -a parts <<<"${d#/}"
  for part in "${parts[@]}"; do
    if [[ -d "$cur/$part" ]]; then cur+="/$part"; continue; fi
    m=()
    for d in "$cur"/*/"$part"; do [[ -d "$d" ]] && m+=("$d"); done
    (( ${#m[@]} == 1 )) || return 1  # tidak ada, atau lebih dari satu kemungkinan
    cur=${m[0]}
  done
  printf '%s' "$cur"
}

# fisio::config::set_project_dirs <folder>...
# Ganti FISIO_PROJECT_DIRS di file konfigurasi. Semua folder harus ada, kalau tidak
# tidak ada yang disimpan. Pengaturan lain di file dibiarkan apa adanya.
fisio::config::set_project_dirs() {
  local d q line="FISIO_PROJECT_DIRS=(" tmp
  local -a dirs=()
  local -A seen=()
  for d in "$@"; do
    d=$(fisio::config::_resolve_dir "$d") || {
      fisio::error "Folder tidak ada: $(fisio::config::_abs "$d" | sed "s|^$HOME|~|")"
      return 1
    }
    [[ -n "${seen[$d]:-}" ]] && continue
    seen[$d]=1 dirs+=("$d")
    # Simpan relatif ke $HOME agar file tetap benar bila nama pengguna berubah.
    # shellcheck disable=SC2016  # "$HOME" harfiah ditulis ke file
    if [[ "$d" == "$HOME" ]]; then q='"$HOME"'
    elif [[ "$d" == "$HOME"/* ]]; then printf -v q '"$HOME"/%q' "${d#"$HOME"/}"
    else printf -v q '%q' "$d"; fi
    line+=" $q"
  done
  (( ${#dirs[@]} )) || { fisio::error "Sebutkan minimal satu folder proyek."; return 1; }
  line+=" )"

  mkdir -p "$(dirname "$FISIO_CONFIG_FILE")" || return 1
  [[ -f "$FISIO_CONFIG_FILE" ]] || fisio::config::template >"$FISIO_CONFIG_FILE"
  tmp="$FISIO_CONFIG_FILE.tmp.$$"
  # Buang nilai lama (juga bentuk array banyak baris), tulis yang baru di bagian proyek.
  LINE=$line awk '
    skip { if (/\)/) skip = 0; next }
    /^[[:space:]]*FISIO_PROJECT_DIRS=/ { if (/=\(/ && !/\)/) skip = 1; next }
    { print }
    !done && /^#[[:space:]]*FISIO_PROJECT_DIRS=/ { print ENVIRON["LINE"]; done = 1 }
    END { if (!done) print ENVIRON["LINE"] }' "$FISIO_CONFIG_FILE" >"$tmp"
  if ! bash -n "$tmp" 2>/dev/null; then
    rm -f -- "$tmp"
    fisio::error "Gagal menyimpan: hasilnya bukan skrip bash yang valid. File tidak diubah."
    return 1
  fi
  mv -f -- "$tmp" "$FISIO_CONFIG_FILE"
  FISIO_PROJECT_DIRS=("${dirs[@]}")
}

# fisio config proyek [FOLDER...] — tanpa argumen: tanya-jawab di terminal.
fisio::config::project_dirs_cmd() {
  local -a dirs=("$@")
  local d reply n
  if (( ${#dirs[@]} == 0 )); then
    fisio::is_tty || fisio::die "Butuh terminal. Tanpa terminal: fisio config proyek <FOLDER>..."
    fisio::ui::header "config" "folder proyek"
    printf '  %sDipindai sekarang:%s\n' "$C_GRAY" "$C_RESET"
    for d in "${FISIO_PROJECT_DIRS[@]}"; do
      if [[ -d "$d" ]]; then printf '    %s✔%s %s\n' "$C_GREEN" "$C_RESET" "${d/#$HOME/\~}"
      else printf '    %s○ %s (tidak ada)%s\n' "$C_GRAY" "${d/#$HOME/\~}" "$C_RESET"; fi
    done
    printf '\n  %sDi mana letak proyek kamu?%s\n' "$C_BOLD" "$C_RESET"
    printf '  %sSatu folder per baris · Tab untuk melengkapi · baris kosong untuk selesai%s\n\n' "$C_GRAY" "$C_RESET"
    while read -e -r -p "  › " reply </dev/tty && [[ -n "$reply" ]]; do
      if d=$(fisio::config::_resolve_dir "$reply"); then
        dirs+=("$d")
        printf '    %s✔ %s%s\n' "$C_GREEN" "${d/#$HOME/\~}" "$C_RESET" >&2
      else
        d=$(fisio::config::_abs "$reply")
        fisio::warn "Folder tidak ada: ${d/#$HOME/\~} (dilewati)"
        fisio::hint "  Ketik awal path lalu tekan Tab, mis: /media/<Tab>"
      fi
    done
    echo
    (( ${#dirs[@]} )) || { fisio::hint "Tidak ada yang diubah."; return 0; }
  fi
  fisio::config::set_project_dirs "${dirs[@]}" || return 1
  fisio::ok "Disimpan ke ${FISIO_CONFIG_FILE/#$HOME/\~}"
  for d in "${FISIO_PROJECT_DIRS[@]}"; do printf '    %s›%s %s\n' "$C_TEAL" "$C_RESET" "${d/#$HOME/\~}" >&2; done
  n=$(fisio::ui::spin "Memindai proyek…" fisio::proyek::list_cached 1 | wc -l)
  fisio::ok "$n proyek ditemukan. Lompat ke salah satunya: fp  (atau fisio proyek)"
}
