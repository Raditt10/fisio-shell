# shellcheck shell=bash
# fisio — dispatcher utama, bantuan, menu interaktif, doctor, config, init.

fisio::help() {
  fisio::ui::logo
  cat <<EOF

  ${C_GRAY}Rawat sistem Linux kamu dari terminal · v${FISIO_VERSION}${C_RESET}

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio [perintah] [opsi]

${C_BOLD}PERINTAH${C_RESET}
  ${C_TEAL}cek${C_RESET}       ${C_GRAY}check${C_RESET}     Pantau CPU, RAM, suhu, disk, baterai, lihat & hentikan proses
  ${C_TEAL}bersih${C_RESET}    ${C_GRAY}clean${C_RESET}     Bersihkan cache, log, Tong Sampah, Docker, snap & node_modules lama
  ${C_TEAL}port${C_RESET}      ${C_GRAY}port${C_RESET}      Lihat siapa yang memakai port dan hentikan prosesnya
  ${C_TEAL}proyek${C_RESET}    ${C_GRAY}project${C_RESET}   Cari & lompat ke folder proyek dengan pencarian fuzzy
  ${C_TEAL}rapikan${C_RESET}   ${C_GRAY}tidy${C_RESET}      Rapikan folder Downloads per jenis file (bisa di-undo)

  ${C_TEAL}doctor${C_RESET}              Periksa dependensi & pemasangan
  ${C_TEAL}config${C_RESET} [proyek]     Atur letak folder proyek & lihat konfigurasi
  ${C_TEAL}init${C_RESET} <bash|zsh>     Cetak integrasi shell (fungsi ${C_BOLD}fp${C_RESET} & pelengkapan)
  ${C_TEAL}version${C_RESET}             Tampilkan versi

${C_BOLD}OPSI GLOBAL${C_RESET}
  -y, --yes        Jawab "ya" untuk semua konfirmasi
  --no-color       Matikan warna (juga menghormati NO_COLOR)
  -h, --help       Tampilkan bantuan
  -V, --version    Tampilkan versi

  Jalankan ${C_BOLD}fisio${C_RESET} tanpa argumen untuk menu interaktif.
  Bantuan per perintah: ${C_BOLD}fisio <perintah> --help${C_RESET}
  Dokumentasi lengkap: ${C_BLUE}https://github.com/Raditt10/fisio${C_RESET}

EOF
}

fisio::version() { printf 'fisio %s\n' "$FISIO_VERSION"; }

# ---------------------------------------------------------------------------
# Menu interaktif
# ---------------------------------------------------------------------------

fisio::menu() {
  local status
  echo
  fisio::ui::logo
  printf '\n  %sRawat sistem Linux kamu dari terminal%s  %sv%s%s\n' "$C_GRAY" "$C_RESET" "$C_DIM" "$FISIO_VERSION" "$C_RESET"
  status=$(FISIO_COLOR=never fisio::cmd::cek --ringkas 2>/dev/null)
  printf '  %s●%s %s\n' "$C_GREEN" "$C_RESET" "$status"

  local -a items=(
    "cek       Periksa kesehatan & proses"
    "bersih    Bersihkan file sampah"
    "port      Kelola port yang terpakai"
    "proyek    Lompat ke folder proyek"
    "rapikan   Rapikan folder Downloads"
    "doctor    Periksa pemasangan fisio"
  )
  if ! fisio::is_tty; then
    echo
    local it
    for it in "${items[@]}"; do printf '  %s›%s %s\n' "$C_TEAL" "$C_RESET" "$it"; done
    echo
    return
  fi
  items+=("keluar    Tutup fisio")

  # Menu berulang: setelah satu perintah selesai, kembali ke menu.
  # Tiap perintah jalan di subshell, jadi `exit`/`fisio::die` di dalamnya
  # dan Ctrl+C hanya menghentikan perintah itu, bukan menunya.
  local pick reply
  while :; do
    pick=$(fisio::ui::choose "Mau periksa apa hari ini?" -- "${items[@]}") || break
    pick=${pick%% *}
    [[ "$pick" == keluar ]] && break
    echo
    trap ':' INT
    ( fisio::dispatch "$pick" )
    trap - INT
    printf '\n  %sEnter untuk kembali ke menu · q untuk keluar%s ' "$C_GRAY" "$C_RESET"
    read -r reply </dev/tty || break
    [[ "$reply" == [qQ]* ]] && break
    echo
  done
  printf '\n  %sSampai jumpa! 👋%s\n\n' "$C_GRAY" "$C_RESET"
}

# ---------------------------------------------------------------------------
# doctor
# ---------------------------------------------------------------------------

fisio::doctor() {
  fisio::ui::header "doctor" "v$FISIO_VERSION"
  local ok=0 warn=0

  _check() { # status label detail
    case "$1" in
      ok) printf '  %s✔%s %-24s %s%s%s\n' "$C_GREEN" "$C_RESET" "$2" "$C_GRAY" "$3" "$C_RESET"; ok=$((ok + 1)) ;;
      opt) printf '  %s○%s %-24s %s%s%s\n' "$C_YELLOW" "$C_RESET" "$2" "$C_GRAY" "$3" "$C_RESET"; warn=$((warn + 1)) ;;
      bad) printf '  %s✘%s %-24s %s%s%s\n' "$C_RED" "$C_RESET" "$2" "$C_GRAY" "$3" "$C_RESET"; warn=$((warn + 1)) ;;
    esac
  }

  fisio::ui::section "WAJIB"
  _check ok "bash ${BASH_VERSION%%(*}" "≥ 4.0"
  local c
  for c in awk ps df du find ss; do
    if fisio::has "$c"; then _check ok "$c" "$(command -v "$c")"; else _check bad "$c" "tidak ditemukan"; fi
  done
  if [[ -r /proc/stat ]]; then _check ok "/proc" "tersedia"; else _check bad "/proc" "tidak tersedia (bukan Linux?)"; fi

  fisio::ui::section "OPSIONAL"
  _opt() { if fisio::has "$1"; then _check ok "$1" "$2"; else _check opt "$1" "$3"; fi; }
  _opt fzf "pencarian fuzzy aktif" "pasang untuk pemilih fuzzy (apt install fzf)"
  _opt gio "Tong Sampah via GIO" "fallback ke implementasi bawaan"
  _opt docker "target bersih: docker" "target docker dilewati"
  _opt journalctl "target bersih: journal" "target journal dilewati"
  _opt lsof "detail port tambahan" "tidak wajib"
  _opt git "info cabang proyek" "tidak wajib"
  _opt systemctl "jadwal rapikan otomatis" "jadwal otomatis tidak tersedia"

  fisio::ui::section "PEMASANGAN"
  _check ok "lokasi" "$FISIO_ROOT"
  if [[ -f "$FISIO_CONFIG_FILE" ]]; then
    _check ok "konfigurasi" "$FISIO_CONFIG_FILE"
  else
    _check opt "konfigurasi" "belum ada — 'fisio config init'"
  fi
  local rc=""
  case "${SHELL##*/}" in zsh) rc=~/.zshrc ;; bash) rc=~/.bashrc ;; esac
  if [[ -n "$rc" ]] && grep -q 'fisio init' "$rc" 2>/dev/null; then
    _check ok "integrasi shell" "$rc"
  else
    _check opt "integrasi shell" "tambahkan: eval \"\$(fisio init ${SHELL##*/})\""
  fi

  printf '\n  %s%d oke%s · %s%d perlu perhatian%s\n\n' "$C_GREEN" "$ok" "$C_RESET" "$C_YELLOW" "$warn" "$C_RESET"
  unset -f _check _opt
}

# ---------------------------------------------------------------------------
# config
# ---------------------------------------------------------------------------

fisio::config_cmd() {
  case "${1:-show}" in
    init)
      if [[ -f "$FISIO_CONFIG_FILE" && "${FISIO_YES:-0}" != 1 ]]; then
        fisio::warn "Konfigurasi sudah ada: $FISIO_CONFIG_FILE"
        fisio::confirm "Timpa dengan templat bawaan?" || return 0
      fi
      mkdir -p "$(dirname "$FISIO_CONFIG_FILE")"
      fisio::config::template >"$FISIO_CONFIG_FILE"
      fisio::ok "Konfigurasi dibuat: $FISIO_CONFIG_FILE"
      ;;
    proyek | project | edit) shift; fisio::config::project_dirs_cmd "$@" ;;
    path) echo "$FISIO_CONFIG_FILE" ;;
    show)
      fisio::ui::header "config" "$FISIO_CONFIG_FILE"
      local v
      for v in FISIO_WARN_CPU FISIO_WARN_MEM FISIO_WARN_SWAP FISIO_WARN_DISK FISIO_WARN_TEMP \
        FISIO_WARN_BATTERY FISIO_JOURNAL_KEEP FISIO_NODE_MODULES_DAYS FISIO_PROJECT_DEPTH \
        FISIO_EDITOR FISIO_DOWNLOADS_DIR FISIO_TIDY_MIN_AGE_MIN FISIO_TIDY_OLD_DAYS; do
        printf '  %s%-26s%s %s\n' "$C_TEAL" "$v" "$C_RESET" "${!v:-${C_GRAY}(kosong)${C_RESET}}"
      done
      printf '  %s%-26s%s %s\n' "$C_TEAL" "FISIO_PROJECT_DIRS" "$C_RESET" "${FISIO_PROJECT_DIRS[*]/#$HOME/\~}"
      echo
      fisio::hint "Atur folder proyek: fisio config proyek"
      ;;
    -h | --help)
      cat <<EOF
${C_BOLD}fisio config${C_RESET} — lihat dan atur konfigurasi

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio config                     Tampilkan nilai yang aktif
  fisio config proyek              Tanya-jawab: di mana letak proyek kamu?
  fisio config proyek <FOLDER>...  Langsung atur folder proyek, mis: fisio config proyek ~/kode
  fisio config init                Buat file konfigurasi dari templat
  fisio config path                Cetak lokasi file konfigurasi

  ${C_BOLD}fisio config edit${C_RESET} sama dengan ${C_BOLD}fisio config proyek${C_RESET}.
EOF
      ;;
    *) fisio::die "Sub-perintah config tidak dikenal: $1" ;;
  esac
}

# ---------------------------------------------------------------------------
# init — integrasi shell
# ---------------------------------------------------------------------------

fisio::init_shell() {
  local sh=${1:-${SHELL##*/}}
  case "$sh" in
    bash | zsh) ;;
    *) fisio::die "Shell tidak didukung: '$sh' (pilih bash atau zsh)" ;;
  esac
  cat <<'EOF'
# >>> integrasi fisio >>>
# fp [kata]  — pilih proyek lalu cd ke sana
fp() {
  case " $* " in
    *" -l "*|*" --daftar "*|*" --list "*|*" -o "*|*" --buka "*|*" --open "*|*" -h "*|*" --help "*)
      command fisio proyek "$@"; return ;;
  esac
  local _fisio_dir
  _fisio_dir="$(command fisio proyek --cetak "$@")" || return
  [ -n "$_fisio_dir" ] && [ -d "$_fisio_dir" ] && cd -- "$_fisio_dir"
}
EOF
  if [[ "$sh" == zsh ]]; then
    printf '_fisio() {\n'
    sed '1d' "$FISIO_ROOT/completions/_fisio" 2>/dev/null | sed 's/^/  /'
    printf '}\n(( $+functions[compdef] )) && compdef _fisio fisio\n'
  else
    cat "$FISIO_ROOT/completions/fisio.bash" 2>/dev/null
  fi
  echo "# <<< integrasi fisio <<<"
}

# ---------------------------------------------------------------------------
# Dispatcher
# ---------------------------------------------------------------------------

fisio::dispatch() {
  local cmd=$1; shift
  case "$cmd" in
    cek | check | sehat | health | h) fisio::cmd::cek "$@" ;;  # sehat: nama lama, tetap jalan
    bersih | clean | c) fisio::cmd::bersih "$@" ;;
    port | ports | p) fisio::cmd::port "$@" ;;
    proyek | project | pr) fisio::cmd::proyek "$@" ;;
    rapikan | tidy | r) fisio::cmd::rapikan "$@" ;;
    doctor | dokter) fisio::doctor ;;
    config | konfigurasi) fisio::config_cmd "$@" ;;
    init) fisio::init_shell "$@" ;;
    menu) fisio::menu ;;
    version | versi) fisio::version ;;
    help | bantuan) fisio::help ;;
    *)
      fisio::error "Perintah tidak dikenal: '$cmd'"
      fisio::hint "Lihat daftar perintah dengan: fisio --help"
      return 2 ;;
  esac
}

fisio::main() {
  local -a args=()
  while (( $# )); do
    case "$1" in
      -y | --yes) export FISIO_YES=1 ;;
      --no-color) export FISIO_COLOR=never ;;
      --color) export FISIO_COLOR=always ;;
      *) args+=("$1") ;;
    esac
    shift
  done
  set -- "${args[@]}"

  fisio::init_colors
  fisio::config::load
  fisio::ensure_dirs

  case "${1:-}" in
    "") fisio::menu ;;
    -h | --help) fisio::help ;;
    -V | --version) fisio::version ;;
    *) fisio::dispatch "$@" ;;
  esac
}
