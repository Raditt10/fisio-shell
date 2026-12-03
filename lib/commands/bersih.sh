# shellcheck shell=bash
# fisio bersih — pembersih sistem yang aman (selalu pratinjau dulu).
# shellcheck disable=SC2034

fisio::bersih::help() {
  cat <<EOF
${C_BOLD}fisio bersih${C_RESET} — kosongkan ruang disk dengan aman

Secara bawaan fisio hanya ${C_BOLD}memindai${C_RESET} lalu menampilkan berapa ruang yang bisa
dikosongkan. Tidak ada yang dihapus sebelum kamu mengonfirmasi.

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio bersih [opsi]

${C_BOLD}OPSI${C_RESET}
  -n, --uji, --dry-run     Hanya pindai & tampilkan, jangan hapus apa pun
  -y, --yes                Bersihkan target bertanda ● tanpa bertanya
  -a, --semua              Sertakan target opsional (○), mis. cache browser
  -o, --hanya ID[,ID]      Hanya target tertentu      (alias: --only)
  -s, --lewati ID[,ID]     Lewati target tertentu      (alias: --skip)
  -l, --daftar             Tampilkan semua ID target   (alias: --list)
  -v, --detail             Tampilkan rincian (mis. daftar node_modules)
  -h, --help               Tampilkan bantuan ini

${C_BOLD}TARGET${C_RESET}
$(fisio::bersih::_list_plain)

${C_BOLD}CONTOH${C_RESET}
  fisio bersih                    ${C_GRAY}# pindai, lalu pilih yang mau dibersihkan${C_RESET}
  fisio bersih --uji --detail     ${C_GRAY}# lihat rincian tanpa menghapus${C_RESET}
  fisio bersih --hanya trash,apt -y
EOF
}

# id | label | default(1=●,0=○) | butuh root(1/0) | deskripsi
FISIO_BERSIH_TARGETS=(
  "trash|Tong Sampah|1|0|File di Tong Sampah"
  "thumbnails|Thumbnail|1|0|Pratinjau gambar yang di-cache"
  "devcache|Cache developer|1|0|pip, npm, yarn, go-build, composer, cargo"
  "apt|Cache APT|1|1|Paket .deb yang sudah terpasang"
  "journal|Log journal|1|1|Log sistem lebih lama dari FISIO_JOURNAL_KEEP"
  "snap|Snap lama|1|1|Revisi snap yang nonaktif"
  "docker|Docker|1|0|Container berhenti, image & cache build tak terpakai"
  "node_modules|node_modules lama|1|0|node_modules proyek yang lama tak disentuh"
  "brew|Homebrew|1|0|Cache unduhan & versi lama Homebrew"
  "browser|Cache browser|0|0|Cache Chrome, Brave, Firefox, Chromium (tutup browser dulu)"
)

fisio::bersih::_list_plain() {
  local t id label def root desc mark
  for t in "${FISIO_BERSIH_TARGETS[@]}"; do
    IFS='|' read -r id label def root desc <<<"$t"
    [[ "$def" == 1 ]] && mark="●" || mark="○"
    [[ "$root" == 1 ]] && desc+=" (sudo)"
    printf '  %s %-14s %s\n' "$mark" "$id" "$desc"
  done
}

# ---------------------------------------------------------------------------
# Path per target
# ---------------------------------------------------------------------------

fisio::bersih::_devcache_paths() {
  local c=${XDG_CACHE_HOME:-$HOME/.cache}
  local p
  for p in "$c/pip" "$HOME/.npm/_cacache" "$c/yarn" "$c/go-build" "$c/composer" \
    "$HOME/.cargo/registry/cache" "$c/pnpm" "$c/deno" "$c/node-gyp" "$c/typescript"; do
    [[ -d "$p" ]] && printf '%s\n' "$p"
  done
}

fisio::bersih::_browser_paths() {
  local c=${XDG_CACHE_HOME:-$HOME/.cache}
  local p
  for p in "$c/google-chrome" "$c/chromium" "$c/BraveSoftware" "$c/mozilla" \
    "$c/microsoft-edge" "$c/vivaldi" "$c/opera"; do
    [[ -d "$p" ]] && printf '%s\n' "$p"
  done
}

fisio::bersih::_node_modules() {
  local -a roots=() d
  for d in "${FISIO_PROJECT_DIRS[@]}"; do [[ -d "$d" ]] && roots+=("$d"); done
  (( ${#roots[@]} )) || return 0
  find "${roots[@]}" -maxdepth $((FISIO_PROJECT_DEPTH + 2)) -type d -name node_modules -prune \
    -mtime +"$FISIO_NODE_MODULES_DAYS" -print 2>/dev/null | sort -u
}

fisio::bersih::_snap_disabled() {
  fisio::has snap || return 0
  snap list --all 2>/dev/null | awk 'NR > 1 && $NF ~ /disabled/ { print $1, $3 }'
}

# Ubah "1.2GB", "350MB", "0B", "12kB" (desimal) menjadi byte.
fisio::bersih::_parse_size() {
  awk '{
    s = $1; n = s + 0; u = s; gsub(/[0-9.]/, "", u); u = toupper(u)
    m = 1
    if (u ~ /^K/) m = 1e3; else if (u ~ /^M/) m = 1e6
    else if (u ~ /^G/) m = 1e9; else if (u ~ /^T/) m = 1e12
    if (u ~ /I/) { if (u ~ /^K/) m = 1024; else if (u ~ /^M/) m = 1048576; else if (u ~ /^G/) m = 1073741824 }
    t += n * m
  } END { printf "%d\n", t }'
}

# ---------------------------------------------------------------------------
# Pengukuran: cetak byte ke stdout, isi B_INFO dengan keterangan.
# Kembalikan 1 bila target tidak berlaku di sistem ini.
# ---------------------------------------------------------------------------

fisio::bersih::size() {
  local id=$1 tdir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash"
  B_INFO="" B_SIZE=0
  case "$id" in
    trash)
      [[ -d "$tdir" ]] || return 1
      local n
      n=$(find "$tdir/files" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)
      B_INFO="$n item"
      B_SIZE=$(fisio::du_bytes "$tdir/files" "$tdir/info" "$tdir/expunged") ;;
    thumbnails)
      B_INFO="${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails"
      B_INFO=${B_INFO/#$HOME/\~}
      B_SIZE=$(fisio::du_bytes "${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails") ;;
    devcache)
      local -a ps=() names=()
      mapfile -t ps < <(fisio::bersih::_devcache_paths)
      (( ${#ps[@]} )) || return 1
      local p
      for p in "${ps[@]}"; do
        p=${p%/_cacache}; p=${p%/registry/cache}; p=${p##*/}; p=${p#.}
        names+=("$p")
      done
      B_INFO=$(IFS=,; echo "${names[*]}")
      B_INFO=${B_INFO//,/, }
      B_SIZE=$(fisio::du_bytes "${ps[@]}") ;;
    apt)
      [[ -d /var/cache/apt/archives ]] && fisio::has apt-get || return 1
      B_INFO="/var/cache/apt/archives"
      B_SIZE=$(find /var/cache/apt/archives -maxdepth 2 -name '*.deb' -printf '%s\n' 2>/dev/null |
        awk '{t += $1} END {print t + 0}') ;;
    journal)
      fisio::has journalctl || return 1
      B_INFO="sisakan ${FISIO_JOURNAL_KEEP} terakhir · ukuran saat ini"
      B_SIZE=$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMGT]?' | head -n1 |
        sed -E 's/([KMGT])$/\1iB/' | fisio::bersih::_parse_size) ;;
    snap)
      fisio::has snap || return 1
      local name rev t=0 n=0 f
      while read -r name rev; do
        [[ -n "$name" ]] || continue
        f="/var/lib/snapd/snaps/${name}_${rev}.snap"
        [[ -f "$f" ]] && t=$((t + $(stat -c %s "$f")))
        n=$((n + 1))
      done < <(fisio::bersih::_snap_disabled)
      B_INFO="$n revisi nonaktif"
      B_SIZE=$t ;;
    docker)
      fisio::has docker && docker info >/dev/null 2>&1 || return 1
      B_INFO="container, image, network & build cache tak terpakai"
      B_SIZE=$(docker system df --format '{{.Reclaimable}}' 2>/dev/null | awk '{print $1}' |
        fisio::bersih::_parse_size) ;;
    node_modules)
      mapfile -t B_NODE_MODULES < <(fisio::bersih::_node_modules)
      B_INFO="${#B_NODE_MODULES[@]} folder > ${FISIO_NODE_MODULES_DAYS} hari"
      (( ${#B_NODE_MODULES[@]} )) && B_SIZE=$(fisio::du_bytes "${B_NODE_MODULES[@]}") ;;
    brew)
      fisio::has brew || return 1
      B_INFO="brew cleanup --prune=all"
      B_SIZE=$(fisio::du_bytes "$(brew --cache 2>/dev/null)") ;;
    browser)
      local -a bs=() names=() p
      mapfile -t bs < <(fisio::bersih::_browser_paths)
      (( ${#bs[@]} )) || return 1
      for p in "${bs[@]}"; do names+=("${p##*/}"); done
      B_INFO=$(IFS=,; echo "${names[*]}")
      B_INFO="${B_INFO//,/, } · tutup browser dulu"
      B_SIZE=$(fisio::du_bytes "${bs[@]}") ;;
    *) return 1 ;;
  esac
  B_SIZE=${B_SIZE:-0}
  return 0
}

# ---------------------------------------------------------------------------
# Pembersihan
# ---------------------------------------------------------------------------

fisio::bersih::_sudo() {
  if (( EUID == 0 )); then "$@"; else sudo "$@"; fi
}

fisio::bersih::clean() {
  local id=$1 tdir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash"
  case "$id" in
    trash)
      if fisio::has gio && gio trash --empty 2>/dev/null; then :; else
        local d
        for d in files info expunged; do
          [[ -d "$tdir/$d" ]] && find "$tdir/$d" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
        done
      fi ;;
    thumbnails)
      local t="${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails"
      [[ -d "$t" ]] && find "$t" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + ;;
    devcache)
      local p
      while IFS= read -r p; do
        fisio::safe_path "$p" && find "$p" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
      done < <(fisio::bersih::_devcache_paths)
      true ;;
    apt) fisio::bersih::_sudo apt-get clean ;;
    journal) fisio::bersih::_sudo journalctl --vacuum-time="$FISIO_JOURNAL_KEEP" >/dev/null 2>&1 ;;
    snap)
      local name rev
      while read -r name rev; do
        [[ -n "$name" ]] && fisio::bersih::_sudo snap remove "$name" --revision="$rev" >/dev/null
      done < <(fisio::bersih::_snap_disabled)
      true ;;
    docker) docker system prune -f >/dev/null ;;
    node_modules)
      local p
      for p in "${B_NODE_MODULES[@]}"; do
        [[ "${p##*/}" == node_modules ]] && fisio::safe_rm "$p"
      done ;;
    brew) brew cleanup --prune=all -s >/dev/null 2>&1 ;;
    browser)
      local p
      while IFS= read -r p; do
        fisio::safe_path "$p" && find "$p" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
      done < <(fisio::bersih::_browser_paths)
      true ;;
  esac
}

# ---------------------------------------------------------------------------
# Alur utama
# ---------------------------------------------------------------------------

fisio::bersih::_in_list() {
  local needle=$1 list=",$2,"
  [[ "$list" == *",$needle,"* ]]
}

fisio::bersih::_free_root() {
  df -P -B1 / 2>/dev/null | awk 'NR == 2 {print $4}'
}

fisio::cmd::bersih() {
  local dry=0 all=0 only="" skip="" detail=0
  while (( $# )); do
    case "$1" in
      -n | --uji | --dry-run) dry=1 ;;
      -a | --semua | --all) all=1 ;;
      -o | --hanya | --only) only=${2:?butuh daftar ID}; shift ;;
      -s | --lewati | --skip) skip=${2:?butuh daftar ID}; shift ;;
      -l | --daftar | --list) fisio::bersih::_list_plain; return ;;
      -v | --detail) detail=1 ;;
      -h | --help) fisio::bersih::help; return ;;
      *) fisio::die "Opsi tidak dikenal: $1 (lihat 'fisio bersih --help')" ;;
    esac
    shift
  done

  local mode_label="pemindaian"
  (( dry )) && mode_label="mode uji · tidak ada yang dihapus"
  fisio::ui::header "bersih" "$mode_label"

  # --- Pindai ---------------------------------------------------------------
  local -a rows=()
  local id label def root size scanfile
  scanfile=$(mktemp)
  B_NODE_MODULES=()
  # shellcheck disable=SC2329  # dipanggil lewat fisio::ui::spin
  _scan() {
    local t id label def root desc size
    for t in "${FISIO_BERSIH_TARGETS[@]}"; do
      IFS='|' read -r id label def root desc <<<"$t"
      [[ -n "$only" ]] && ! fisio::bersih::_in_list "$id" "$only" && continue
      [[ -n "$skip" ]] && fisio::bersih::_in_list "$id" "$skip" && continue
      fisio::bersih::size "$id" || continue
      printf '%s|%s|%s|%s|%s|%s\n' "$id" "$label" "$def" "$root" "$B_SIZE" "$B_INFO"
      if [[ "$id" == node_modules ]]; then
        local p
        for p in "${B_NODE_MODULES[@]}"; do printf 'NM|%s\n' "$p"; done
      fi
    done >"$scanfile"
  }
  fisio::ui::spin "Memindai sistem…" _scan
  unset -f _scan

  local line
  while IFS= read -r line; do
    if [[ "$line" == NM\|* ]]; then B_NODE_MODULES+=("${line#NM|}"); else rows+=("$line"); fi
  done <"$scanfile"
  rm -f "$scanfile"

  if (( ${#rows[@]} == 0 )); then
    fisio::ok "Tidak ada target yang cocok untuk dibersihkan."
    return 0
  fi

  # --- Tabel ----------------------------------------------------------------
  local i=1 total=0 info mark sel_default=() sc sizestr
  printf '  %s%-3s %-20s %10s   %s%s\n' "$C_GRAY" "#" "  Target" "Ukuran" "Keterangan" "$C_RESET"
  for line in "${rows[@]}"; do
    IFS='|' read -r id label def root size info <<<"$line"
    local selected=$def
    (( all )) && selected=1
    [[ -n "$only" ]] && selected=1
    if (( selected )); then mark="${C_GREEN}●${C_RESET}"; sel_default+=("$i"); total=$((total + size))
    else mark="${C_GRAY}○${C_RESET}"; fi
    sizestr=$(fisio::human_bytes "$size")
    [[ "$id" == journal ]] && sizestr="≤ $sizestr"
    if (( size == 0 )); then sc=$C_GRAY sizestr="—"
    elif (( size >= 1073741824 )); then sc=$C_YELLOW
    else sc=$C_WHITE; fi
    [[ "$root" == 1 ]] && info="sudo · $info"
    local bytes_len
    bytes_len=$(printf '%s' "$sizestr" | wc -c)
    printf '  %s%-3s%s %s %-18s %s%*s%s   %s%s%s\n' "$C_TEAL" "$i" "$C_RESET" "$mark" "$label" \
      "$sc$C_BOLD" $((10 + bytes_len - ${#sizestr})) "$sizestr" "$C_RESET" "$C_GRAY" "$info" "$C_RESET"
    if [[ "$id" == node_modules ]] && (( detail )) && (( ${#B_NODE_MODULES[@]} )); then
      local p
      for p in "${B_NODE_MODULES[@]}"; do
        printf '        %s└ %s%s\n' "$C_GRAY" "${p/#$HOME/\~}" "$C_RESET"
      done
    fi
    i=$((i + 1))
  done
  printf '  %s%s%s\n' "$C_GRAY$C_DIM" "────────────────────────────────────────────────────────────" "$C_RESET"
  printf '  %sDapat dikosongkan%s %s%s≈ %s%s\n\n' "$C_BOLD" "$C_RESET" "$C_GREEN" "$C_BOLD" \
    "$(fisio::human_bytes "$total")" "$C_RESET"

  if (( dry )); then
    fisio::hint "Mode uji: tidak ada yang dihapus. Jalankan 'fisio bersih' untuk membersihkan."
    echo
    return 0
  fi

  # --- Pilih ----------------------------------------------------------------
  local -a chosen=("${sel_default[@]}")
  if [[ "${FISIO_YES:-0}" != 1 ]]; then
    if ! fisio::is_tty; then
      fisio::hint "Bukan terminal interaktif. Tambahkan -y untuk membersihkan tanpa bertanya."
      return 0
    fi
    local reply
    printf '  %s?%s Nomor yang dibersihkan %s[Enter = ●, a = semua, q = batal, mis. 1 3 4]%s: ' \
      "$C_MAGENTA" "$C_RESET" "$C_GRAY" "$C_RESET" >&2
    read -r reply </dev/tty || reply=q
    case "$reply" in
      q | Q | n | N) fisio::info "Dibatalkan. Tidak ada yang dihapus."; return 0 ;;
      "") ;;
      a | A) chosen=(); for ((i = 1; i <= ${#rows[@]}; i++)); do chosen+=("$i"); done ;;
      *)
        chosen=()
        local n
        for n in ${reply//,/ }; do
          [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#rows[@]} )) && chosen+=("$n")
        done ;;
    esac
    (( ${#chosen[@]} )) || { fisio::info "Tidak ada yang dipilih."; return 0; }
  fi

  # --- sudo sekali di depan bila perlu --------------------------------------
  local need_root=0 have_root=1 n
  for n in "${chosen[@]}"; do
    IFS='|' read -r _ _ _ root _ _ <<<"${rows[$((n - 1))]}"
    [[ "$root" == 1 ]] && need_root=1
  done
  if (( need_root && EUID != 0 )); then
    fisio::info "Beberapa target butuh hak akses root."
    sudo -v 2>/dev/null || { have_root=0; fisio::warn "sudo gagal — target bertanda sudo dilewati."; }
  fi

  # --- Bersihkan ------------------------------------------------------------
  echo
  local before after freed sum=0 free_before free_after
  free_before=$(fisio::bersih::_free_root)
  for n in "${chosen[@]}"; do
    IFS='|' read -r id label _ root size _ <<<"${rows[$((n - 1))]}"
    if [[ "$root" == 1 ]] && (( ! have_root )); then
      printf '  %s–%s %-20s %sdilewati (butuh sudo)%s\n' "$C_GRAY" "$C_RESET" "$label" "$C_GRAY" "$C_RESET"
      continue
    fi
    before=$size
    if fisio::ui::spin "Membersihkan $label…" fisio::bersih::clean "$id"; then
      after=0
      fisio::bersih::size "$id" 2>/dev/null && after=$B_SIZE
      freed=$((before - after))
      (( freed < 0 )) && freed=0
      sum=$((sum + freed))
      printf '  %s✔%s %-20s %s%s dibebaskan%s\n' "$C_GREEN" "$C_RESET" "$label" "$C_GRAY" \
        "$(fisio::human_bytes "$freed")" "$C_RESET"
    else
      printf '  %s✘%s %-20s %sgagal%s\n' "$C_RED" "$C_RESET" "$label" "$C_RED" "$C_RESET"
    fi
  done
  free_after=$(fisio::bersih::_free_root)
  printf '\n  %s✨ Selesai!%s %s%s%s dibebaskan.' "$C_BOLD" "$C_RESET" "$C_GREEN$C_BOLD" \
    "$(fisio::human_bytes "$sum")" "$C_RESET"
  if [[ -n "$free_before" && -n "$free_after" ]]; then
    printf ' %sRuang kosong di /: %s → %s%s' "$C_GRAY" "$(fisio::human_bytes "$free_before")" \
      "$(fisio::human_bytes "$free_after")" "$C_RESET"
  fi
  printf '\n\n'
}
