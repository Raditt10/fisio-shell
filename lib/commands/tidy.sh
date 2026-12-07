# shellcheck shell=bash
# fisio tidy — sort the Downloads folder by file type.

fisio::tidy::help() {
  cat <<EOF
${C_BOLD}fisio tidy${C_RESET} — sort your Downloads folder by file type

Top-level files are moved into subfolders:
  Images · Videos · Audio · Documents · Archives · Installers · Code · Fonts · Other
Folders, hidden files, unfinished downloads (.part, .crdownload) and files
newer than FISIO_TIDY_MIN_AGE_MIN minutes are left alone.
Every run is logged, so you can revert it with ${C_BOLD}--undo${C_RESET}.

${C_BOLD}USAGE${C_RESET}
  fisio tidy [options]

${C_BOLD}OPTIONS${C_RESET}
  -n, --dry-run              Show the plan without moving anything
  -y, --yes                  Tidy without asking
  -d, --dir DIR              Folder to tidy (default: $FISIO_DOWNLOADS_DIR)
  -u, --undo                 Revert the last tidy
      --old [DAYS]           Move files older than DAYS (default ${FISIO_TIDY_OLD_DAYS}) to Trash
      --schedule install|remove|status
                             Tidy automatically every day (systemd --user timer)
  -v, --verbose              Show every file name
  -h, --help                 Show this help

${C_BOLD}EXAMPLES${C_RESET}
  fisio tidy                 ${C_GRAY}# show the plan, then confirm${C_RESET}
  fisio tidy --undo          ${C_GRAY}# put everything back${C_RESET}
  fisio tidy --old 60        ${C_GRAY}# move files > 60 days old to Trash${C_RESET}
  fisio tidy --schedule install
EOF
}

FISIO_TIDY_CATEGORIES=(Images Videos Audio Documents Archives Installers Code Fonts Other)

fisio::tidy::category() {
  local name=$1 ext
  [[ "$name" == *.* ]] || { echo Other; return; }
  ext=${name##*.}
  ext=${ext,,}
  case "$name" in
    *.pkg.tar.zst | *.pkg.tar.xz) echo Installers; return ;;  # Arch packages, not plain archives
    *.tar.gz | *.tar.xz | *.tar.bz2 | *.tar.zst | *.TAR.GZ) echo Archives; return ;;
  esac
  case "$ext" in
    jpg | jpeg | png | gif | webp | svg | bmp | tif | tiff | heic | heif | ico | avif | raw | psd | xcf) echo Images ;;
    mp4 | mkv | avi | mov | webm | flv | wmv | m4v | mpg | mpeg | 3gp) echo Videos ;;
    mp3 | wav | flac | ogg | oga | m4a | aac | opus | wma | mid | midi) echo Audio ;;
    pdf | doc | docx | xls | xlsx | ppt | pptx | odt | ods | odp | txt | md | rtf | csv | epub | pages | key | numbers | tex) echo Documents ;;
    zip | rar | 7z | tar | gz | tgz | bz2 | xz | zst | lz | lzma | cab) echo Archives ;;
    deb | rpm | appimage | flatpakref | flatpak | snap | exe | msi | dmg | pkg | apk | iso | img | run | bin) echo Installers ;;
    py | js | mjs | ts | tsx | jsx | json | html | htm | css | scss | sql | java | kt | c | h | cpp | hpp | go | rs | php | rb | sh | bash | zsh | ipynb | yaml | yml | toml | xml | lua | dart | swift | vue | svelte | env | ini | conf | log) echo Code ;;
    ttf | otf | woff | woff2 | eot) echo Fonts ;;
    *) echo Other ;;
  esac
}

fisio::tidy::category_color() {
  case "$1" in
    Images) printf '%s' "$C_MAGENTA" ;;
    Videos) printf '%s' "$C_RED" ;;
    Audio) printf '%s' "$C_ORANGE" ;;
    Documents) printf '%s' "$C_BLUE" ;;
    Archives) printf '%s' "$C_YELLOW" ;;
    Installers) printf '%s' "$C_GREEN" ;;
    Code) printf '%s' "$C_TEAL" ;;
    *) printf '%s' "$C_GRAY" ;;
  esac
}

# Find an unused destination name: "report (1).pdf", "report (2).pdf", ...
# Third argument: destinations already planned (newline-separated).
fisio::tidy::unique_dest() {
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

# Plan lines: "category<TAB>size<TAB>source<TAB>destination"
fisio::tidy::plan() {
  local dir=$1 f name cat dest planned="" size
  while IFS= read -r -d '' f; do
    name=${f##*/}
    case "${name,,}" in
      *.part | *.crdownload | *.download | *.tmp | *.partial | *.!ut | *.opdownload) continue ;;
    esac
    cat=$(fisio::tidy::category "$name")
    dest=$(fisio::tidy::unique_dest "$dir/$cat" "$name" "$planned")
    planned+="$dest"$'\n'
    size=$(stat -c %s -- "$f" 2>/dev/null || echo 0)
    printf '%s\t%s\t%s\t%s\n' "$cat" "$size" "$f" "$dest"
  done < <(find "$dir" -mindepth 1 -maxdepth 1 -type f ! -name '.*' \
    -mmin +"$FISIO_TIDY_MIN_AGE_MIN" -print0 2>/dev/null | sort -z)
}

# On-disk log names kept from earlier releases so existing undo history keeps working.
fisio::tidy::_log_dir() { echo "$FISIO_STATE_DIR/rapikan"; }

fisio::tidy::apply() {
  local plan=$1 logdir log moved=0 failed=0 cat size src dst
  logdir=$(fisio::tidy::_log_dir)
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

fisio::tidy::undo() {
  local logdir log src dst back=0 skip=0 dir
  logdir=$(fisio::tidy::_log_dir)
  log="$logdir/terakhir.log"
  fisio::ui::header "tidy" "undo last tidy"
  if [[ ! -e "$log" ]]; then
    fisio::info "Nothing to undo."
    echo
    return 0
  fi
  local real n
  real=$(readlink -f "$log")
  n=$(wc -l <"$real")
  printf '  Tidy %s%s%s · %d files\n\n' "$C_BOLD" "$(basename "$real" .log)" "$C_RESET" "$n"
  fisio::confirm "Move all files back where they were?" y || { fisio::info "Cancelled."; return 0; }
  local -a dirs=()
  while IFS=$'\t' read -r src dst; do
    if [[ -e "$dst" && ! -e "$src" ]] && mv -n -- "$dst" "$src" 2>/dev/null; then
      back=$((back + 1))
      dirs+=("${dst%/*}")
    else
      skip=$((skip + 1))
    fi
  done <"$real"
  # Remove category folders that are now empty
  for dir in $(printf '%s\n' "${dirs[@]}" | sort -u); do
    rmdir -- "$dir" 2>/dev/null || true
  done
  rm -f -- "$log"
  mv -f -- "$real" "$real.undone" 2>/dev/null || true
  fisio::ok "Restored $back files."
  (( skip )) && fisio::warn "Skipped $skip files (moved/deleted since, or name clash)."
  echo
}

fisio::tidy::old() {
  local dir=$1 days=$2 f total=0 n=0 size age
  [[ "$days" =~ ^[0-9]+$ ]] || fisio::die "Invalid number of days: $days"
  fisio::ui::header "tidy" "files older than $days days" "${dir/#$HOME/\~}"
  local -a files=()
  while IFS= read -r -d '' f; do files+=("$f"); done < <(
    find "$dir" -mindepth 1 -maxdepth 2 -type f ! -name '.*' -mtime +"$days" -print0 2>/dev/null | sort -z)
  if (( ${#files[@]} == 0 )); then
    fisio::ok "No files older than $days days."
    echo
    return 0
  fi
  local now
  now=$(date +%s)
  for f in "${files[@]}"; do
    size=$(stat -c %s -- "$f" 2>/dev/null || echo 0)
    age=$(( (now - $(stat -c %Y -- "$f")) / 86400 ))
    total=$((total + size)) n=$((n + 1))
    if (( n <= 25 )) || [[ "${R_VERBOSE:-0}" == 1 ]]; then
      printf '  %s%9s%s  %s%4d days%s  %s\n' "$C_WHITE" "$(fisio::human_bytes "$size")" "$C_RESET" \
        "$C_GRAY" "$age" "$C_RESET" "${f#"$dir"/}"
    fi
  done
  (( n > 25 )) && [[ "${R_VERBOSE:-0}" != 1 ]] && fisio::hint "… and $((n - 25)) more (use --verbose)"
  printf '\n  %s%d files%s · %s%s%s\n\n' "$C_BOLD" "$n" "$C_RESET" "$C_YELLOW$C_BOLD" "$(fisio::human_bytes "$total")" "$C_RESET"
  [[ "${R_DRY:-0}" == 1 ]] && { fisio::hint "Dry run: nothing was moved."; echo; return 0; }
  fisio::confirm "Move $n files to Trash?" || { fisio::info "Cancelled."; return 0; }
  fisio::trash "${files[@]}"
  fisio::ok "Moved $n files ($(fisio::human_bytes "$total")) to Trash. Restore them from your file manager if needed."
  echo
}

# Units from releases that ran the old command name; they would fail now.
fisio::tidy::_remove_legacy_units() {
  systemctl --user disable --now fisio-rapikan.timer >/dev/null 2>&1 || true
  rm -f -- "$1/fisio-rapikan.service" "$1/fisio-rapikan.timer"
}

fisio::tidy::schedule() {
  local action=${1:-status} udir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  local svc="$udir/fisio-tidy.service" tmr="$udir/fisio-tidy.timer"
  fisio::has systemctl || fisio::die "systemd is not available on this system."
  local bin
  bin=$(command -v fisio 2>/dev/null || echo "$FISIO_ROOT/bin/fisio")
  case "$action" in
    install)
      fisio::tidy::_remove_legacy_units "$udir"
      mkdir -p "$udir"
      cat >"$svc" <<EOF
[Unit]
Description=fisio — tidy the Downloads folder

[Service]
Type=oneshot
ExecStart=$bin --yes --no-color tidy
EOF
      cat >"$tmr" <<'EOF'
[Unit]
Description=fisio — tidy the Downloads folder daily

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=15m

[Install]
WantedBy=timers.target
EOF
      systemctl --user daemon-reload
      if systemctl --user enable --now fisio-tidy.timer >/dev/null 2>&1; then
        fisio::ok "Schedule on: Downloads will be tidied every day."
      else
        fisio::die "Could not enable the systemd timer."
      fi
      fisio::hint "Status: systemctl --user list-timers fisio-tidy.timer"
      ;;
    remove)
      fisio::tidy::_remove_legacy_units "$udir"
      systemctl --user disable --now fisio-tidy.timer >/dev/null 2>&1 || true
      rm -f -- "$svc" "$tmr"
      systemctl --user daemon-reload
      fisio::ok "Daily tidy schedule removed."
      ;;
    status)
      if systemctl --user is-active fisio-tidy.timer >/dev/null 2>&1; then
        fisio::ok "Schedule is on."
        systemctl --user list-timers fisio-tidy.timer --no-pager 2>/dev/null | sed 's/^/  /' >&2
      else
        fisio::info "No schedule set. Turn it on with: fisio tidy --schedule install"
      fi
      ;;
    *) fisio::die "Unknown schedule action: $action (install|remove|status)" ;;
  esac
}

fisio::cmd::tidy() {
  local dir=$FISIO_DOWNLOADS_DIR mode=tidy days=$FISIO_TIDY_OLD_DAYS sched=""
  R_DRY=0 R_VERBOSE=0
  while (( $# )); do
    case "$1" in
      -n | --dry-run) R_DRY=1 ;;
      -d | --dir) dir=${2:?--dir needs a folder path}; shift ;;
      -u | --undo) mode=undo ;;
      --old)
        mode=old
        if [[ "${2:-}" =~ ^[0-9]+$ ]]; then days=$2; shift; fi ;;
      --schedule) mode=schedule sched=${2:-status}; [[ $# -gt 1 ]] && shift ;;
      -v | --verbose) R_VERBOSE=1 ;;
      -h | --help) fisio::tidy::help; return ;;
      *) fisio::die "Unknown option: $1 (see 'fisio tidy --help')" ;;
    esac
    shift
  done

  case "$mode" in
    undo) fisio::tidy::undo; return ;;
    schedule) fisio::tidy::schedule "$sched"; return ;;
  esac

  [[ -d "$dir" ]] || fisio::die "Folder not found: $dir"
  dir=$(cd "$dir" && pwd -P)
  fisio::safe_path "$dir" || fisio::die "Refusing to tidy a system or home folder: $dir"

  if [[ "$mode" == old ]]; then fisio::tidy::old "$dir" "$days"; return; fi

  local label="plan"
  (( R_DRY )) && label="dry run · nothing will be moved"
  fisio::ui::header "tidy" "${dir/#$HOME/\~}" "$label"

  local plan
  plan=$(fisio::tidy::plan "$dir")
  if [[ -z "$plan" ]]; then
    fisio::ok "Already tidy! Nothing to move."
    echo
    return 0
  fi

  local cat count size total=0 nfiles=0 c shown f name
  for cat in "${FISIO_TIDY_CATEGORIES[@]}"; do
    count=$(awk -F'\t' -v c="$cat" '$1 == c' <<<"$plan" | wc -l)
    (( count )) || continue
    size=$(awk -F'\t' -v c="$cat" '$1 == c {t += $2} END {print t + 0}' <<<"$plan")
    total=$((total + size)) nfiles=$((nfiles + count))
    c=$(fisio::tidy::category_color "$cat")
    printf '  %s■%s %s%-11s%s %s%3d files%s %s%9s%s\n' "$c" "$C_RESET" "$C_BOLD" "$cat/" "$C_RESET" \
      "$C_WHITE" "$count" "$C_RESET" "$C_GRAY" "$(fisio::human_bytes "$size")" "$C_RESET"
    shown=0
    while IFS=$'\t' read -r _ _ f _; do
      name=${f##*/}
      if (( R_VERBOSE )) || (( shown < 3 )); then
        (( ${#name} > 60 )) && name="${name:0:57}…"
        printf '      %s└ %s%s\n' "$C_GRAY" "$name" "$C_RESET"
      fi
      shown=$((shown + 1))
    done < <(awk -F'\t' -v c="$cat" '$1 == c' <<<"$plan")
    (( ! R_VERBOSE && shown > 3 )) && printf '      %s  … %d more%s\n' "$C_GRAY$C_DIM" $((shown - 3)) "$C_RESET"
  done
  printf '\n  %s%d files%s · %s will be sorted into %d folders\n\n' "$C_BOLD" "$nfiles" "$C_RESET" \
    "$(fisio::human_bytes "$total")" "$(cut -f1 <<<"$plan" | sort -u | wc -l)"

  if (( R_DRY )); then
    fisio::hint "Dry run: nothing was moved. Run 'fisio tidy' to tidy for real."
    echo
    return 0
  fi
  if ! fisio::confirm "Tidy now?" y; then
    fisio::info "Cancelled. Nothing was moved."
    return 0
  fi

  fisio::tidy::apply "$plan"
  fisio::ok "Tidied $R_MOVED files."
  (( R_FAILED )) && fisio::warn "Could not move $R_FAILED files."
  fisio::hint "Changed your mind? Undo with: fisio tidy --undo"
  echo
}
