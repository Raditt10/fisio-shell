# shellcheck shell=bash
# fisio rapikan — rapikan folder Downloads berdasarkan jenis file.

fisio::rapikan::help() {
  cat <<EOF
${C_BOLD}fisio rapikan${C_RESET} — rapikan folder Downloads per jenis file

File di tingkat teratas folder dipindahkan ke subfolder:
  Gambar · Video · Audio · Dokumen · Arsip · Installer · Kode · Font · Lainnya
Folder, file tersembunyi, unduhan yang belum selesai (.part, .crdownload) dan
file yang lebih muda dari FISIO_TIDY_MIN_AGE_MIN menit tidak disentuh.
Setiap perapian dicatat sehingga bisa dibatalkan dengan ${C_BOLD}--batal${C_RESET}.

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio rapikan [opsi]

${C_BOLD}OPSI${C_RESET}
  -n, --uji, --dry-run       Tampilkan rencana tanpa memindahkan apa pun
  -y, --yes                  Langsung rapikan tanpa bertanya
  -d, --folder DIR           Folder yang dirapikan (bawaan: $FISIO_DOWNLOADS_DIR)
  -u, --batal, --undo        Kembalikan perapian terakhir
      --lama [HARI]          Buang file lebih tua dari HARI (bawaan ${FISIO_TIDY_OLD_DAYS}) ke Tong Sampah
      --jadwal pasang|hapus|status
                             Rapikan otomatis setiap hari (systemd --user timer)
  -v, --detail               Tampilkan semua nama file
  -h, --help                 Tampilkan bantuan ini

${C_BOLD}CONTOH${C_RESET}
  fisio rapikan              ${C_GRAY}# lihat rencana, lalu konfirmasi${C_RESET}
  fisio rapikan --batal      ${C_GRAY}# kembalikan seperti semula${C_RESET}
  fisio rapikan --lama 60    ${C_GRAY}# buang file > 60 hari ke Tong Sampah${C_RESET}
  fisio rapikan --jadwal pasang
EOF
}

FISIO_RAPIKAN_CATEGORIES=(Gambar Video Audio Dokumen Arsip Installer Kode Font Lainnya)

fisio::rapikan::category() {
  local name=$1 ext
  [[ "$name" == *.* ]] || { echo Lainnya; return; }
  ext=${name##*.}
  ext=${ext,,}
  case "$name" in
    *.tar.gz | *.tar.xz | *.tar.bz2 | *.tar.zst | *.TAR.GZ) echo Arsip; return ;;
  esac
  case "$ext" in
    jpg | jpeg | png | gif | webp | svg | bmp | tif | tiff | heic | heif | ico | avif | raw | psd | xcf) echo Gambar ;;
    mp4 | mkv | avi | mov | webm | flv | wmv | m4v | mpg | mpeg | 3gp) echo Video ;;
    mp3 | wav | flac | ogg | oga | m4a | aac | opus | wma | mid | midi) echo Audio ;;
    pdf | doc | docx | xls | xlsx | ppt | pptx | odt | ods | odp | txt | md | rtf | csv | epub | pages | key | numbers | tex) echo Dokumen ;;
    zip | rar | 7z | tar | gz | tgz | bz2 | xz | zst | lz | lzma | cab) echo Arsip ;;
    deb | rpm | appimage | flatpakref | flatpak | snap | exe | msi | dmg | pkg | apk | iso | img | run | bin) echo Installer ;;
    py | js | mjs | ts | tsx | jsx | json | html | htm | css | scss | sql | java | kt | c | h | cpp | hpp | go | rs | php | rb | sh | bash | zsh | ipynb | yaml | yml | toml | xml | lua | dart | swift | vue | svelte | env | ini | conf | log) echo Kode ;;
    ttf | otf | woff | woff2 | eot) echo Font ;;
    *) echo Lainnya ;;
  esac
}

fisio::rapikan::category_color() {
  case "$1" in
    Gambar) printf '%s' "$C_MAGENTA" ;;
    Video) printf '%s' "$C_RED" ;;
    Audio) printf '%s' "$C_ORANGE" ;;
    Dokumen) printf '%s' "$C_BLUE" ;;
    Arsip) printf '%s' "$C_YELLOW" ;;
    Installer) printf '%s' "$C_GREEN" ;;
    Kode) printf '%s' "$C_TEAL" ;;
    *) printf '%s' "$C_GRAY" ;;
  esac
}

# Cari nama tujuan yang belum dipakai: "laporan (1).pdf", "laporan (2).pdf", ...
# Argumen ketiga: daftar tujuan yang sudah direncanakan (dipisah baris baru).
fisio::rapikan::unique_dest() {
  local dir=$1 name=$2 planned=${3:-} base ext cand n=1
  cand="$dir/$name"
  if [[ ! -e "$cand" ]] && ! grep -qxF -- "$cand" <<<"$planned"; then echo "$cand"; return; fi
  if [[ "$name" == ?*.* ]]; then base=${name%.*} ext=".${name##*.}"; else base=$name ext=""; fi
  while :; do
    cand="$dir/$base ($n)$ext"
    if [[ ! -e "$cand" ]] && ! grep -qxF -- "$cand" <<<"$planned"; then echo "$cand"; return; fi
    n=$((n + 1))
  done
}

# Rencana: baris "kategori<TAB>ukuran<TAB>sumber<TAB>tujuan"
fisio::rapikan::plan() {
  local dir=$1 f name cat dest planned="" size
  while IFS= read -r -d '' f; do
    name=${f##*/}
    case "${name,,}" in
      *.part | *.crdownload | *.download | *.tmp | *.partial | *.!ut | *.opdownload) continue ;;
    esac
    cat=$(fisio::rapikan::category "$name")
    dest=$(fisio::rapikan::unique_dest "$dir/$cat" "$name" "$planned")
    planned+="$dest"$'\n'
    size=$(stat -c %s -- "$f" 2>/dev/null || echo 0)
    printf '%s\t%s\t%s\t%s\n' "$cat" "$size" "$f" "$dest"
  done < <(find "$dir" -mindepth 1 -maxdepth 1 -type f ! -name '.*' \
    -mmin +"$FISIO_TIDY_MIN_AGE_MIN" -print0 2>/dev/null | sort -z)
}

fisio::rapikan::_log_dir() { echo "$FISIO_STATE_DIR/rapikan"; }

fisio::rapikan::apply() {
  local plan=$1 logdir log moved=0 failed=0 cat size src dst
  logdir=$(fisio::rapikan::_log_dir)
  mkdir -p "$logdir"
  log="$logdir/$(date +%Y%m%d-%H%M%S).log"
  while IFS=$'\t' read -r cat size src dst; do
    [[ -n "$src" ]] || continue
    mkdir -p -- "${dst%/*}"
    if [[ ! -e "$dst" ]] && mv -n -- "$src" "$dst" 2>/dev/null; then
      printf '%s\t%s\n' "$src" "$dst" >>"$log"
      moved=$((moved + 1))
    else
      failed=$((failed + 1))
    fi
  done <<<"$plan"
  [[ -s "$log" ]] && ln -sfn "$log" "$logdir/terakhir.log"
  R_MOVED=$moved R_FAILED=$failed
}

fisio::rapikan::undo() {
  local logdir log src dst back=0 skip=0 dir
  logdir=$(fisio::rapikan::_log_dir)
  log="$logdir/terakhir.log"
  fisio::ui::header "rapikan" "batalkan perapian terakhir"
  if [[ ! -e "$log" ]]; then
    fisio::info "Tidak ada perapian yang bisa dibatalkan."
    echo
    return 0
  fi
  local real n
  real=$(readlink -f "$log")
  n=$(wc -l <"$real")
  printf '  Perapian %s%s%s · %d file\n\n' "$C_BOLD" "$(basename "$real" .log)" "$C_RESET" "$n"
  fisio::confirm "Kembalikan semua file ke tempat semula?" y || { fisio::info "Dibatalkan."; return 0; }
  local -a dirs=()
  while IFS=$'\t' read -r src dst; do
    if [[ -e "$dst" && ! -e "$src" ]] && mv -n -- "$dst" "$src" 2>/dev/null; then
      back=$((back + 1))
      dirs+=("${dst%/*}")
    else
      skip=$((skip + 1))
    fi
  done <"$real"
  # Hapus folder kategori yang kini kosong
  for dir in $(printf '%s\n' "${dirs[@]}" | sort -u); do
    rmdir -- "$dir" 2>/dev/null || true
  done
  rm -f -- "$log"
  mv -f -- "$real" "$real.dibatalkan" 2>/dev/null || true
  fisio::ok "$back file dikembalikan."
  (( skip )) && fisio::warn "$skip file dilewati (sudah dipindah/dihapus atau nama bentrok)."
  echo
}

fisio::rapikan::old() {
  local dir=$1 days=$2 f total=0 n=0 size age
  [[ "$days" =~ ^[0-9]+$ ]] || fisio::die "Jumlah hari tidak valid: $days"
  fisio::ui::header "rapikan" "file lebih tua dari $days hari" "${dir/#$HOME/\~}"
  local -a files=()
  while IFS= read -r -d '' f; do files+=("$f"); done < <(
    find "$dir" -mindepth 1 -maxdepth 2 -type f ! -name '.*' -mtime +"$days" -print0 2>/dev/null | sort -z)
  if (( ${#files[@]} == 0 )); then
    fisio::ok "Tidak ada file lebih tua dari $days hari."
    echo
    return 0
  fi
  local now
  now=$(date +%s)
  for f in "${files[@]}"; do
    size=$(stat -c %s -- "$f" 2>/dev/null || echo 0)
    age=$(( (now - $(stat -c %Y -- "$f")) / 86400 ))
    total=$((total + size)) n=$((n + 1))
    if (( n <= 25 )) || [[ "${R_DETAIL:-0}" == 1 ]]; then
      printf '  %s%9s%s  %s%4d hari%s  %s\n' "$C_WHITE" "$(fisio::human_bytes "$size")" "$C_RESET" \
        "$C_GRAY" "$age" "$C_RESET" "${f#"$dir"/}"
    fi
  done
  (( n > 25 )) && [[ "${R_DETAIL:-0}" != 1 ]] && fisio::hint "… dan $((n - 25)) file lainnya (pakai --detail)"
  printf '\n  %s%d file%s · %s%s%s\n\n' "$C_BOLD" "$n" "$C_RESET" "$C_YELLOW$C_BOLD" "$(fisio::human_bytes "$total")" "$C_RESET"
  [[ "${R_DRY:-0}" == 1 ]] && { fisio::hint "Mode uji: tidak ada yang dibuang."; echo; return 0; }
  fisio::confirm "Pindahkan $n file ke Tong Sampah?" || { fisio::info "Dibatalkan."; return 0; }
  fisio::trash "${files[@]}"
  fisio::ok "$n file ($(fisio::human_bytes "$total")) dipindahkan ke Tong Sampah. Pulihkan dari pengelola file bila perlu."
  echo
}

fisio::rapikan::schedule() {
  local action=${1:-status} udir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  local svc="$udir/fisio-rapikan.service" tmr="$udir/fisio-rapikan.timer"
  fisio::has systemctl || fisio::die "systemd tidak tersedia di sistem ini."
  local bin
  bin=$(command -v fisio 2>/dev/null || echo "$FISIO_ROOT/bin/fisio")
  case "$action" in
    pasang | install)
      mkdir -p "$udir"
      cat >"$svc" <<EOF
[Unit]
Description=fisio — rapikan folder Downloads

[Service]
Type=oneshot
ExecStart=$bin --yes --no-color rapikan
EOF
      cat >"$tmr" <<'EOF'
[Unit]
Description=fisio — rapikan folder Downloads setiap hari

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=15m

[Install]
WantedBy=timers.target
EOF
      systemctl --user daemon-reload
      if systemctl --user enable --now fisio-rapikan.timer >/dev/null 2>&1; then
        fisio::ok "Jadwal aktif: Downloads dirapikan otomatis setiap hari."
      else
        fisio::die "Gagal mengaktifkan timer systemd."
      fi
      fisio::hint "Status: systemctl --user list-timers fisio-rapikan.timer"
      ;;
    hapus | remove | uninstall)
      systemctl --user disable --now fisio-rapikan.timer >/dev/null 2>&1 || true
      rm -f -- "$svc" "$tmr"
      systemctl --user daemon-reload
      fisio::ok "Jadwal rapikan otomatis dihapus."
      ;;
    status)
      if systemctl --user is-active fisio-rapikan.timer >/dev/null 2>&1; then
        fisio::ok "Jadwal aktif."
        systemctl --user list-timers fisio-rapikan.timer --no-pager 2>/dev/null | sed 's/^/  /' >&2
      else
        fisio::info "Jadwal belum dipasang. Pasang dengan: fisio rapikan --jadwal pasang"
      fi
      ;;
    *) fisio::die "Pilihan jadwal tidak dikenal: $action (pasang|hapus|status)" ;;
  esac
}

fisio::cmd::rapikan() {
  local dir=$FISIO_DOWNLOADS_DIR mode=tidy days=$FISIO_TIDY_OLD_DAYS sched=""
  R_DRY=0 R_DETAIL=0
  while (( $# )); do
    case "$1" in
      -n | --uji | --dry-run) R_DRY=1 ;;
      -d | --folder | --dir) dir=${2:?butuh path folder}; shift ;;
      -u | --batal | --undo) mode=undo ;;
      --lama | --old)
        mode=old
        if [[ "${2:-}" =~ ^[0-9]+$ ]]; then days=$2; shift; fi ;;
      --jadwal | --schedule) mode=schedule sched=${2:-status}; [[ $# -gt 1 ]] && shift ;;
      -v | --detail) R_DETAIL=1 ;;
      -h | --help) fisio::rapikan::help; return ;;
      *) fisio::die "Opsi tidak dikenal: $1 (lihat 'fisio rapikan --help')" ;;
    esac
    shift
  done

  case "$mode" in
    undo) fisio::rapikan::undo; return ;;
    schedule) fisio::rapikan::schedule "$sched"; return ;;
  esac

  [[ -d "$dir" ]] || fisio::die "Folder tidak ditemukan: $dir"
  dir=$(cd "$dir" && pwd -P)
  fisio::safe_path "$dir" || fisio::die "Menolak merapikan folder sistem/home: $dir"

  if [[ "$mode" == old ]]; then fisio::rapikan::old "$dir" "$days"; return; fi

  local label="rencana"
  (( R_DRY )) && label="mode uji · tidak ada yang dipindah"
  fisio::ui::header "rapikan" "${dir/#$HOME/\~}" "$label"

  local plan
  plan=$(fisio::rapikan::plan "$dir")
  if [[ -z "$plan" ]]; then
    fisio::ok "Sudah rapi! Tidak ada file yang perlu dipindahkan."
    echo
    return 0
  fi

  local cat count size total=0 nfiles=0 c shown f name
  for cat in "${FISIO_RAPIKAN_CATEGORIES[@]}"; do
    count=$(awk -F'\t' -v c="$cat" '$1 == c' <<<"$plan" | wc -l)
    (( count )) || continue
    size=$(awk -F'\t' -v c="$cat" '$1 == c {t += $2} END {print t + 0}' <<<"$plan")
    total=$((total + size)) nfiles=$((nfiles + count))
    c=$(fisio::rapikan::category_color "$cat")
    printf '  %s■%s %s%-10s%s %s%3d file%s  %s%9s%s\n' "$c" "$C_RESET" "$C_BOLD" "$cat/" "$C_RESET" \
      "$C_WHITE" "$count" "$C_RESET" "$C_GRAY" "$(fisio::human_bytes "$size")" "$C_RESET"
    shown=0
    while IFS=$'\t' read -r _ _ f _; do
      name=${f##*/}
      if (( R_DETAIL )) || (( shown < 3 )); then
        (( ${#name} > 60 )) && name="${name:0:57}…"
        printf '      %s└ %s%s\n' "$C_GRAY" "$name" "$C_RESET"
      fi
      shown=$((shown + 1))
    done < <(awk -F'\t' -v c="$cat" '$1 == c' <<<"$plan")
    (( ! R_DETAIL && shown > 3 )) && printf '      %s  … %d lainnya%s\n' "$C_GRAY$C_DIM" $((shown - 3)) "$C_RESET"
  done
  printf '\n  %s%d file%s · %s akan dirapikan ke %d folder\n\n' "$C_BOLD" "$nfiles" "$C_RESET" \
    "$(fisio::human_bytes "$total")" "$(cut -f1 <<<"$plan" | sort -u | wc -l)"

  if (( R_DRY )); then
    fisio::hint "Mode uji: tidak ada yang dipindah. Jalankan 'fisio rapikan' untuk merapikan."
    echo
    return 0
  fi
  if ! fisio::confirm "Rapikan sekarang?" y; then
    fisio::info "Dibatalkan. Tidak ada yang dipindah."
    return 0
  fi

  fisio::rapikan::apply "$plan"
  fisio::ok "$R_MOVED file dirapikan."
  (( R_FAILED )) && fisio::warn "$R_FAILED file gagal dipindah."
  fisio::hint "Berubah pikiran? Kembalikan dengan: fisio rapikan --batal"
  echo
}
