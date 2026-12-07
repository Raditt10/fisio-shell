# shellcheck shell=bash
# fisio clean — safe system cleaner (always previews first).
# shellcheck disable=SC2034

fisio::clean::help() {
  cat <<EOF
${C_BOLD}fisio clean${C_RESET} — free up disk space safely

By default fisio only ${C_BOLD}scans${C_RESET} and shows how much space can be freed.
Nothing is deleted until you confirm.

${C_BOLD}USAGE${C_RESET}
  fisio clean [options]

${C_BOLD}OPTIONS${C_RESET}
  -n, --dry-run            Scan and show only, delete nothing
  -y, --yes                Clean targets marked ● without asking
  -a, --all                Include optional targets (○), e.g. browser cache
  -o, --only ID[,ID]       Only these targets
  -s, --skip ID[,ID]       Skip these targets
  -l, --list               List all target IDs
  -v, --verbose            Show details (e.g. the node_modules list)
  -h, --help               Show this help

${C_BOLD}TARGETS${C_RESET}
$(fisio::clean::_list_plain)

${C_BOLD}EXAMPLES${C_RESET}
  fisio clean                     ${C_GRAY}# scan, then pick what to clean${C_RESET}
  fisio clean --dry-run -v        ${C_GRAY}# see details without deleting${C_RESET}
  fisio clean --only trash,apt -y
EOF
}

# id | label | default(1=●,0=○) | needs root(1/0) | description
FISIO_CLEAN_TARGETS=(
  "trash|Trash|1|0|Files in the Trash"
  "thumbnails|Thumbnails|1|0|Cached image previews"
  "devcache|Developer cache|1|0|pip, npm, yarn, go-build, composer, cargo"
  "apt|APT cache|1|1|Already-installed .deb packages"
  "journal|Journal logs|1|1|System logs older than FISIO_JOURNAL_KEEP"
  "snap|Old snaps|1|1|Disabled snap revisions"
  "docker|Docker|1|0|Stopped containers, unused images & build cache"
  "node_modules|Old node_modules|1|0|node_modules in projects untouched for a while"
  "brew|Homebrew|1|0|Homebrew download cache & old versions"
  "browser|Browser cache|0|0|Chrome, Brave, Firefox, Chromium cache (close the browser first)"
)

fisio::clean::_list_plain() {
  local t id label def root desc mark
  for t in "${FISIO_CLEAN_TARGETS[@]}"; do
    IFS='|' read -r id label def root desc <<<"$t"
    [[ "$def" == 1 ]] && mark="●" || mark="○"
    [[ "$root" == 1 ]] && desc+=" (sudo)"
    printf '  %s %-14s %s\n' "$mark" "$id" "$desc"
  done
}

# ---------------------------------------------------------------------------
# Paths per target
# ---------------------------------------------------------------------------

fisio::clean::_devcache_paths() {
  local c=${XDG_CACHE_HOME:-$HOME/.cache}
  local p
  for p in "$c/pip" "$HOME/.npm/_cacache" "$c/yarn" "$c/go-build" "$c/composer" \
    "$HOME/.cargo/registry/cache" "$c/pnpm" "$c/deno" "$c/node-gyp" "$c/typescript"; do
    [[ -d "$p" ]] && printf '%s\n' "$p"
  done
}

fisio::clean::_browser_paths() {
  local c=${XDG_CACHE_HOME:-$HOME/.cache}
  local p
  for p in "$c/google-chrome" "$c/chromium" "$c/BraveSoftware" "$c/mozilla" \
    "$c/microsoft-edge" "$c/vivaldi" "$c/opera"; do
    [[ -d "$p" ]] && printf '%s\n' "$p"
  done
}

fisio::clean::_node_modules() {
  local -a roots=() d
  for d in "${FISIO_PROJECT_DIRS[@]}"; do [[ -d "$d" ]] && roots+=("$d"); done
  (( ${#roots[@]} )) || return 0
  find "${roots[@]}" -maxdepth $((FISIO_PROJECT_DEPTH + 2)) -type d -name node_modules -prune \
    -mtime +"$FISIO_NODE_MODULES_DAYS" -print 2>/dev/null | sort -u
}

fisio::clean::_snap_disabled() {
  fisio::has snap || return 0
  snap list --all 2>/dev/null | awk 'NR > 1 && $NF ~ /disabled/ { print $1, $3 }'
}

# Convert "1.2GB", "350MB", "0B", "12kB" (decimal) to bytes.
fisio::clean::_parse_size() {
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
# Measuring: sets CLEAN_SIZE (bytes) and CLEAN_INFO (description).
# Returns 1 if the target does not apply to this system.
# ---------------------------------------------------------------------------

fisio::clean::size() {
  local id=$1 tdir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash"
  CLEAN_INFO="" CLEAN_SIZE=0
  case "$id" in
    trash)
      [[ -d "$tdir" ]] || return 1
      local n
      n=$(find "$tdir/files" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)
      CLEAN_INFO="$n items"
      CLEAN_SIZE=$(fisio::du_bytes "$tdir/files" "$tdir/info" "$tdir/expunged") ;;
    thumbnails)
      CLEAN_INFO="${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails"
      CLEAN_INFO=${CLEAN_INFO/#$HOME/\~}
      CLEAN_SIZE=$(fisio::du_bytes "${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails") ;;
    devcache)
      local -a ps=() names=()
      mapfile -t ps < <(fisio::clean::_devcache_paths)
      (( ${#ps[@]} )) || return 1
      local p
      for p in "${ps[@]}"; do
        p=${p%/_cacache}; p=${p%/registry/cache}; p=${p##*/}; p=${p#.}
        names+=("$p")
      done
      CLEAN_INFO=$(IFS=,; echo "${names[*]}")
      CLEAN_INFO=${CLEAN_INFO//,/, }
      CLEAN_SIZE=$(fisio::du_bytes "${ps[@]}") ;;
    apt)
      [[ -d /var/cache/apt/archives ]] && fisio::has apt-get || return 1
      CLEAN_INFO="/var/cache/apt/archives"
      CLEAN_SIZE=$(find /var/cache/apt/archives -maxdepth 2 -name '*.deb' -printf '%s\n' 2>/dev/null |
        awk '{t += $1} END {print t + 0}') ;;
    journal)
      fisio::has journalctl || return 1
      CLEAN_INFO="keeps the last ${FISIO_JOURNAL_KEEP} · current size"
      CLEAN_SIZE=$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMGT]?' | head -n1 |
        sed -E 's/([KMGT])$/\1iB/' | fisio::clean::_parse_size) ;;
    snap)
      fisio::has snap || return 1
      local name rev t=0 n=0 f
      while read -r name rev; do
        [[ -n "$name" ]] || continue
        f="/var/lib/snapd/snaps/${name}_${rev}.snap"
        [[ -f "$f" ]] && t=$((t + $(stat -c %s "$f")))
        n=$((n + 1))
      done < <(fisio::clean::_snap_disabled)
      CLEAN_INFO="$n disabled revisions"
      CLEAN_SIZE=$t ;;
    docker)
      fisio::has docker && docker info >/dev/null 2>&1 || return 1
      CLEAN_INFO="unused containers, images, networks & build cache"
      CLEAN_SIZE=$(docker system df --format '{{.Reclaimable}}' 2>/dev/null | awk '{print $1}' |
        fisio::clean::_parse_size) ;;
    node_modules)
      mapfile -t CLEAN_NODE_MODULES < <(fisio::clean::_node_modules)
      CLEAN_INFO="${#CLEAN_NODE_MODULES[@]} folders > ${FISIO_NODE_MODULES_DAYS} days"
      (( ${#CLEAN_NODE_MODULES[@]} )) && CLEAN_SIZE=$(fisio::du_bytes "${CLEAN_NODE_MODULES[@]}") ;;
    brew)
      fisio::has brew || return 1
      CLEAN_INFO="brew cleanup --prune=all"
      CLEAN_SIZE=$(fisio::du_bytes "$(brew --cache 2>/dev/null)") ;;
    browser)
      local -a bs=() names=() p
      mapfile -t bs < <(fisio::clean::_browser_paths)
      (( ${#bs[@]} )) || return 1
      for p in "${bs[@]}"; do names+=("${p##*/}"); done
      CLEAN_INFO=$(IFS=,; echo "${names[*]}")
      CLEAN_INFO="${CLEAN_INFO//,/, } · close the browser first"
      CLEAN_SIZE=$(fisio::du_bytes "${bs[@]}") ;;
    *) return 1 ;;
  esac
  CLEAN_SIZE=${CLEAN_SIZE:-0}
  return 0
}

# ---------------------------------------------------------------------------
# Cleaning
# ---------------------------------------------------------------------------

fisio::clean::_sudo() {
  if (( EUID == 0 )); then "$@"; else sudo "$@"; fi
}

fisio::clean::clean() {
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
      done < <(fisio::clean::_devcache_paths)
      true ;;
    apt) fisio::clean::_sudo apt-get clean ;;
    journal) fisio::clean::_sudo journalctl --vacuum-time="$FISIO_JOURNAL_KEEP" >/dev/null 2>&1 ;;
    snap)
      local name rev
      while read -r name rev; do
        [[ -n "$name" ]] && fisio::clean::_sudo snap remove "$name" --revision="$rev" >/dev/null
      done < <(fisio::clean::_snap_disabled)
      true ;;
    docker) docker system prune -f >/dev/null ;;
    node_modules)
      local p
      for p in "${CLEAN_NODE_MODULES[@]}"; do
        [[ "${p##*/}" == node_modules ]] && fisio::safe_rm "$p"
      done ;;
    brew) brew cleanup --prune=all -s >/dev/null 2>&1 ;;
    browser)
      local p
      while IFS= read -r p; do
        fisio::safe_path "$p" && find "$p" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
      done < <(fisio::clean::_browser_paths)
      true ;;
  esac
}

# ---------------------------------------------------------------------------
# Main flow
# ---------------------------------------------------------------------------

fisio::clean::_in_list() {
  local needle=$1 list=",$2,"
  [[ "$list" == *",$needle,"* ]]
}

fisio::clean::_free_root() {
  df -P -B1 / 2>/dev/null | awk 'NR == 2 {print $4}'
}

fisio::cmd::clean() {
  local dry=0 all=0 only="" skip="" verbose=0
  while (( $# )); do
    case "$1" in
      -n | --dry-run) dry=1 ;;
      -a | --all) all=1 ;;
      -o | --only) only=${2:?needs a list of IDs}; shift ;;
      -s | --skip) skip=${2:?needs a list of IDs}; shift ;;
      -l | --list) fisio::clean::_list_plain; return ;;
      -v | --verbose) verbose=1 ;;
      -h | --help) fisio::clean::help; return ;;
      *) fisio::die "Unknown option: $1 (see 'fisio clean --help')" ;;
    esac
    shift
  done

  local mode_label="scan"
  (( dry )) && mode_label="dry run · nothing will be deleted"
  fisio::ui::header "clean" "$mode_label"

  # --- Scan ----------------------------------------------------------------
  local -a rows=()
  local id label def root size scanfile
  scanfile=$(mktemp)
  CLEAN_NODE_MODULES=()
  # shellcheck disable=SC2329  # called via fisio::ui::spin
  _scan() {
    local t id label def root desc size
    for t in "${FISIO_CLEAN_TARGETS[@]}"; do
      IFS='|' read -r id label def root desc <<<"$t"
      [[ -n "$only" ]] && ! fisio::clean::_in_list "$id" "$only" && continue
      [[ -n "$skip" ]] && fisio::clean::_in_list "$id" "$skip" && continue
      fisio::clean::size "$id" || continue
      printf '%s|%s|%s|%s|%s|%s\n' "$id" "$label" "$def" "$root" "$CLEAN_SIZE" "$CLEAN_INFO"
      if [[ "$id" == node_modules ]]; then
        local p
        for p in "${CLEAN_NODE_MODULES[@]}"; do printf 'NM|%s\n' "$p"; done
      fi
    done >"$scanfile"
  }
  fisio::ui::spin "Scanning system…" _scan
  unset -f _scan

  local line
  while IFS= read -r line; do
    if [[ "$line" == NM\|* ]]; then CLEAN_NODE_MODULES+=("${line#NM|}"); else rows+=("$line"); fi
  done <"$scanfile"
  rm -f "$scanfile"

  if (( ${#rows[@]} == 0 )); then
    fisio::ok "Nothing to clean."
    return 0
  fi

  # --- Table ----------------------------------------------------------------
  local i=1 total=0 info mark sel_default=() sc sizestr
  printf '  %s%-3s %-20s %10s   %s%s\n' "$C_GRAY" "#" "  Target" "Size" "Details" "$C_RESET"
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
    if [[ "$id" == node_modules ]] && (( verbose )) && (( ${#CLEAN_NODE_MODULES[@]} )); then
      local p
      for p in "${CLEAN_NODE_MODULES[@]}"; do
        printf '        %s└ %s%s\n' "$C_GRAY" "${p/#$HOME/\~}" "$C_RESET"
      done
    fi
    i=$((i + 1))
  done
  printf '  %s%s%s\n' "$C_GRAY$C_DIM" "────────────────────────────────────────────────────────────" "$C_RESET"
  printf '  %sCan be freed%s %s%s≈ %s%s\n\n' "$C_BOLD" "$C_RESET" "$C_GREEN" "$C_BOLD" \
    "$(fisio::human_bytes "$total")" "$C_RESET"

  if (( dry )); then
    fisio::hint "Dry run: nothing was deleted. Run 'fisio clean' to clean."
    echo
    return 0
  fi

  # --- Pick -----------------------------------------------------------------
  local -a chosen=("${sel_default[@]}")
  if [[ "${FISIO_YES:-0}" != 1 ]]; then
    if ! fisio::is_tty; then
      fisio::hint "Not an interactive terminal. Add -y to clean without asking."
      return 0
    fi
    local reply
    printf '  %s?%s Numbers to clean %s[Enter = ●, a = all, q = cancel, e.g. 1 3 4]%s: ' \
      "$C_MAGENTA" "$C_RESET" "$C_GRAY" "$C_RESET" >&2
    read -r reply </dev/tty || reply=q
    case "$reply" in
      q | Q | n | N) fisio::info "Cancelled. Nothing was deleted."; return 0 ;;
      "") ;;
      a | A) chosen=(); for ((i = 1; i <= ${#rows[@]}; i++)); do chosen+=("$i"); done ;;
      *)
        chosen=()
        local n
        for n in ${reply//,/ }; do
          [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#rows[@]} )) && chosen+=("$n")
        done ;;
    esac
    (( ${#chosen[@]} )) || { fisio::info "Nothing selected."; return 0; }
  fi

  # --- sudo once up front if needed ----------------------------------------
  local need_root=0 have_root=1 n
  for n in "${chosen[@]}"; do
    IFS='|' read -r _ _ _ root _ _ <<<"${rows[$((n - 1))]}"
    [[ "$root" == 1 ]] && need_root=1
  done
  if (( need_root && EUID != 0 )); then
    fisio::info "Some targets need root access."
    sudo -v 2>/dev/null || { have_root=0; fisio::warn "sudo failed — skipping targets marked sudo."; }
  fi

  # --- Clean ---------------------------------------------------------------
  echo
  local before after freed sum=0 free_before free_after
  free_before=$(fisio::clean::_free_root)
  for n in "${chosen[@]}"; do
    IFS='|' read -r id label _ root size _ <<<"${rows[$((n - 1))]}"
    if [[ "$root" == 1 ]] && (( ! have_root )); then
      printf '  %s–%s %-20s %sskipped (needs sudo)%s\n' "$C_GRAY" "$C_RESET" "$label" "$C_GRAY" "$C_RESET"
      continue
    fi
    before=$size
    if fisio::ui::spin "Cleaning $label…" fisio::clean::clean "$id"; then
      after=0
      fisio::clean::size "$id" 2>/dev/null && after=$CLEAN_SIZE
      freed=$((before - after))
      (( freed < 0 )) && freed=0
      sum=$((sum + freed))
      printf '  %s✔%s %-20s %s%s freed%s\n' "$C_GREEN" "$C_RESET" "$label" "$C_GRAY" \
        "$(fisio::human_bytes "$freed")" "$C_RESET"
    else
      printf '  %s✘%s %-20s %sfailed%s\n' "$C_RED" "$C_RESET" "$label" "$C_RED" "$C_RESET"
    fi
  done
  free_after=$(fisio::clean::_free_root)
  printf '\n  %s✨ Done!%s %s%s%s freed.' "$C_BOLD" "$C_RESET" "$C_GREEN$C_BOLD" \
    "$(fisio::human_bytes "$sum")" "$C_RESET"
  if [[ -n "$free_before" && -n "$free_after" ]]; then
    printf ' %sFree space on /: %s → %s%s' "$C_GRAY" "$(fisio::human_bytes "$free_before")" \
      "$(fisio::human_bytes "$free_after")" "$C_RESET"
  fi
  printf '\n\n'
}
