# shellcheck shell=bash
# fisio project — find & jump to project folders.

fisio::project::help() {
  cat <<EOF
${C_BOLD}fisio project${C_RESET} — find and jump to project folders

fisio scans the folders in FISIO_PROJECT_DIRS for git repositories and
projects (package.json, go.mod, Cargo.toml, pyproject.toml, composer.json, …).
Projects you opened recently are listed first (★).

${C_BOLD}USAGE${C_RESET}
  fisio project [WORD] [options]
  fp [WORD]                     ${C_GRAY}# with shell integration: cd right away${C_RESET}

${C_BOLD}OPTIONS${C_RESET}
  -o, --open               Open the chosen project in an editor (FISIO_EDITOR / \$EDITOR / code)
  -p, --print              Print the project path only (used by the fp function)
  -l, --list               List all projects in a table
  -r, --refresh            Rescan (ignore the 10-minute cache)
  -h, --help               Show this help

${C_BOLD}SHELL INTEGRATION${C_RESET}
  A child process can't change its parent shell's folder. Add this line to
  ~/.zshrc or ~/.bashrc so ${C_BOLD}fp${C_RESET} can cd directly:

    eval "\$(fisio init zsh)"     ${C_GRAY}# or: fisio init bash${C_RESET}

  Without it, fisio opens a new shell in the project folder (type exit to return).

${C_BOLD}EXAMPLES${C_RESET}
  fp                       ${C_GRAY}# pick a project, then cd${C_RESET}
  fp api                   ${C_GRAY}# filter by name; if only one matches, cd right away${C_RESET}
  fisio project web --open ${C_GRAY}# open the "web" project in your editor${C_RESET}
EOF
}

FISIO_PROJECT_MARKERS=(
  package.json go.mod Cargo.toml pyproject.toml requirements.txt setup.py composer.json
  pom.xml build.gradle build.gradle.kts Gemfile pubspec.yaml deno.json CMakeLists.txt
  mix.exs Makefile docker-compose.yml compose.yaml
)

# Scan and print project paths (one per line), without duplicates or nesting.
fisio::project::scan() {
  local -a roots=() d name_expr=()
  for d in "${FISIO_PROJECT_DIRS[@]}"; do [[ -d "$d" ]] && roots+=("${d%/}"); done
  (( ${#roots[@]} )) || return 0
  local m first=1
  for m in "${FISIO_PROJECT_MARKERS[@]}"; do
    (( first )) || name_expr+=(-o)
    name_expr+=(-name "$m")
    first=0
  done

  find "${roots[@]}" -maxdepth "$FISIO_PROJECT_DEPTH" \
    \( -name node_modules -o -name vendor -o -name .venv -o -name venv -o -name target \
       -o -name dist -o -name build -o -name .cache -o -name __pycache__ -o -name .next \
       -o -name .idea -o -name .vscode -o -name .Trash -o -name .local -o -name .cargo \
       -o -name .npm -o -name .rustup -o -name pkg \) -prune \
    -o \( -type d -name '.*' ! -name .git \) -prune \
    -o -name .git -printf 'G\t%h\n' -prune \
    -o -type f \( "${name_expr[@]}" \) -printf 'M\t%h\n' 2>/dev/null |
    awk -F'\t' -v roots="$(printf '%s\n' "${roots[@]}")" '
      BEGIN { n = split(roots, r, "\n"); for (i = 1; i <= n; i++) isroot[r[i]] = 1 }
      $1 == "G" { git[$2] = 1; next }
      $1 == "M" { if (!($2 in isroot)) mark[$2] = 1 }
      END {
        for (p in git) all[p] = "G"
        for (p in mark) if (!(p in all)) all[p] = "M"
        for (p in all) print p
      }' |
    sort |
    awk '
      # drop folders nested inside another project
      { if (last != "" && index($0, last "/") == 1) next; print; last = $0 }'
}

fisio::project::_cache_file() {
  local key
  key=$(printf '%s\n' "$FISIO_PROJECT_DEPTH" "${FISIO_PROJECT_DIRS[@]}" | cksum | cut -d' ' -f1)
  echo "$FISIO_CACHE_DIR/project-$key.list"
}
fisio::project::_recent_file() {
  # Carry over the recent list from the pre-English file name.
  [[ -f "$FISIO_STATE_DIR/proyek-terakhir" && ! -e "$FISIO_STATE_DIR/project-recent" ]] &&
    mv -- "$FISIO_STATE_DIR/proyek-terakhir" "$FISIO_STATE_DIR/project-recent"
  echo "$FISIO_STATE_DIR/project-recent"
}

fisio::project::list_cached() {
  local refresh=${1:-0} cache age now
  cache=$(fisio::project::_cache_file)
  if (( ! refresh )) && [[ -s "$cache" ]]; then
    now=$(date +%s)
    age=$(( now - $(stat -c %Y "$cache" 2>/dev/null || echo 0) ))
    if (( age < 600 )); then cat "$cache"; return; fi
  fi
  fisio::project::scan | tee "$cache.tmp" && mv -f "$cache.tmp" "$cache"
}

fisio::project::type() {
  local p=$1
  [[ -f "$p/package.json" ]] && { [[ -f "$p/deno.json" ]] && echo Deno || echo Node; return; }
  [[ -f "$p/go.mod" ]] && { echo Go; return; }
  [[ -f "$p/Cargo.toml" ]] && { echo Rust; return; }
  [[ -f "$p/pyproject.toml" || -f "$p/requirements.txt" || -f "$p/setup.py" ]] && { echo Python; return; }
  [[ -f "$p/composer.json" ]] && { echo PHP; return; }
  [[ -f "$p/pom.xml" || -f "$p/build.gradle" || -f "$p/build.gradle.kts" ]] && { echo Java; return; }
  [[ -f "$p/Gemfile" ]] && { echo Ruby; return; }
  [[ -f "$p/pubspec.yaml" ]] && { echo Flutter; return; }
  [[ -f "$p/deno.json" ]] && { echo Deno; return; }
  [[ -f "$p/mix.exs" ]] && { echo Elixir; return; }
  [[ -f "$p/CMakeLists.txt" ]] && { echo C/C++; return; }
  [[ -f "$p/docker-compose.yml" || -f "$p/compose.yaml" ]] && { echo Docker; return; }
  [[ -f "$p/Makefile" ]] && { echo Make; return; }
  echo Git
}

fisio::project::branch() {
  local head
  [[ -f "$1/.git/HEAD" ]] || return 0
  head=$(<"$1/.git/HEAD")
  if [[ "$head" == "ref: refs/heads/"* ]]; then echo "${head#ref: refs/heads/}"; else echo "${head:0:7}"; fi
}

fisio::project::type_color() {
  case "$1" in
    Node | Deno) printf '%s' "$C_GREEN" ;;
    Go) printf '%s' "$C_TEAL" ;;
    Rust) printf '%s' "$C_ORANGE" ;;
    Python) printf '%s' "$C_YELLOW" ;;
    PHP) printf '%s' "$C_MAGENTA" ;;
    Java | Ruby) printf '%s' "$C_RED" ;;
    Flutter) printf '%s' "$C_BLUE" ;;
    *) printf '%s' "$C_GRAY" ;;
  esac
}

fisio::project::remember() {
  local f p=$1
  f=$(fisio::project::_recent_file)
  mkdir -p "$(dirname "$f")"
  { printf '%s\t%s\n' "$(date +%s)" "$p"; cat "$f" 2>/dev/null; } |
    awk -F'\t' '!seen[$2]++' | head -n 50 >"$f.tmp"
  mv -f "$f.tmp" "$f"
}

# Sort: recently opened first, then alphabetically by folder name.
fisio::project::sorted() {
  local refresh=$1 recent
  recent=$(fisio::project::_recent_file)
  fisio::project::list_cached "$refresh" |
    awk -F'\t' -v rf="$recent" '
      BEGIN { while ((getline l < rf) > 0) { split(l, a, "\t"); if (!(a[2] in rank)) rank[a[2]] = ++n } }
      {
        name = $0; sub(/.*\//, "", name)
        if ($0 in rank) printf "0\t%05d\t%s\t%s\n", rank[$0], tolower(name), $0
        else printf "1\t00000\t%s\t%s\n", tolower(name), $0
      }' | sort -t$'\t' -k1,1 -k2,2n -k3,3 | cut -f4 | awk 'NF'
}

# Display row: "★ name   Type · branch   ~/path<TAB>path"
fisio::project::rows() {
  local refresh=$1 query=${2:-} p name type branch star rel tc recent_set
  recent_set=$(cut -f2 "$(fisio::project::_recent_file)" 2>/dev/null | head -n 10)
  while IFS= read -r p; do
    [[ -d "$p" ]] || continue
    name=${p##*/}
    if [[ -n "$query" ]]; then
      [[ "${p,,}" == *"${query,,}"* ]] || continue
    fi
    type=$(fisio::project::type "$p")
    branch=$(fisio::project::branch "$p")
    star=" "
    grep -qxF -- "$p" <<<"$recent_set" && star="${C_YELLOW}★${C_RESET}"
    rel=${p/#$HOME/\~}
    tc=$(fisio::project::type_color "$type")
    (( ${#name} > 26 )) && name="${name:0:25}…"
    (( ${#branch} > 13 )) && branch="${branch:0:12}…"
    printf '%s %s%-26s%s %s%-8s%s %s%-14s%s %s%s%s\t%s\n' "$star" "$C_BOLD" "$name" "$C_RESET" \
      "$tc" "$type" "$C_RESET" "$C_GRAY" "${branch:+ $branch}" "$C_RESET" "$C_DIM" "$rel" "$C_RESET" "$p"
  done < <(fisio::project::sorted "$refresh")
}

fisio::project::open_editor() {
  local p=$1 ed=${FISIO_EDITOR:-}
  if [[ -z "$ed" ]]; then
    for ed in code codium cursor zed subl nvim vim nano; do fisio::has "$ed" && break; done
  fi
  fisio::has "${ed%% *}" || fisio::die "No editor found. Add FISIO_EDITOR=code to ${FISIO_CONFIG_FILE/#$HOME/\~}"
  fisio::ok "Opening ${p/#$HOME/\~} in ${ed%% *}"
  case "${ed%% *}" in
    vim | nvim | vi | nano | micro | hx | helix | emacs)
      (cd "$p" && $ed .) ;;
    *)
      # shellcheck disable=SC2086
      (cd "$p" && nohup $ed "$p" >/dev/null 2>&1 &) ;;
  esac
}

fisio::project::table() {
  local refresh=$1 query=$2 line count=0
  local -a rows=()
  mapfile -t rows < <(fisio::project::rows "$refresh" "$query")
  count=${#rows[@]}
  fisio::ui::header "project" "$count projects found"
  for line in "${rows[@]}"; do printf '  %s\n' "${line%%$'\t'*}"; done
  echo
  (( count )) || fisio::hint "No projects. Set your project folders: fisio config project"
  fisio::hint "Scanned folders: ${FISIO_PROJECT_DIRS[*]/#$HOME/\~}"
  echo
}

fisio::cmd::project() {
  local action=auto refresh=0 query=""
  while (( $# )); do
    case "$1" in
      -o | --open) action=open ;;
      -p | --print) action=print ;;
      -l | --list) action=list ;;
      -r | --refresh) refresh=1 ;;
      -h | --help) fisio::project::help; return ;;
      -*) fisio::die "Unknown option: $1 (see 'fisio project --help')" ;;
      *) query=${query:+$query }$1 ;;
    esac
    shift
  done

  if [[ "$action" == list ]]; then fisio::project::table "$refresh" "$query"; return; fi

  local -a rows=()
  mapfile -t rows < <(fisio::project::rows "$refresh" "$query")
  if (( ${#rows[@]} == 0 )); then
    if [[ -n "$query" ]]; then fisio::error "No projects match '$query'."
    else fisio::error "No projects found in: ${FISIO_PROJECT_DIRS[*]/#$HOME/\~}"
    fi
    fisio::hint "Set your project folders: fisio config project"
    return 1
  fi

  local pick
  if (( ${#rows[@]} == 1 )) && [[ -n "$query" ]]; then
    pick=${rows[0]#*$'\t'}
  else
    fisio::is_tty || [[ -t 2 ]] || fisio::die "An interactive terminal is needed to pick a project."
    # Without fzf: filter first when the list is long
    if ! fisio::has fzf && (( ${#rows[@]} > 30 )) && [[ -z "$query" ]]; then
      local q
      printf '  %s?%s %d projects. Type a keyword to filter (Enter = show all): ' \
        "$C_MAGENTA" "$C_RESET" "${#rows[@]}" >&2
      read -r q </dev/tty || q=""
      [[ -n "$q" ]] && mapfile -t rows < <(fisio::project::rows 0 "$q")
    fi
    local preview="git -C {2} log --oneline --color=always -8 2>/dev/null; echo; ls -A --color=always {2}"
    pick=$(fisio::ui::choose "Project" --preview "$preview" --query "" -- "${rows[@]}") || return 130
  fi
  [[ -n "$pick" && -d "$pick" ]] || return 1
  fisio::project::remember "$pick"

  case "$action" in
    print) printf '%s\n' "$pick" ;;
    open) fisio::project::open_editor "$pick" ;;
    auto)
      if [[ -t 1 ]]; then
        fisio::ok "Entering ${pick/#$HOME/\~}  ${C_GRAY}(type exit to return)${C_RESET}"
        fisio::hint "Tip: add  eval \"\$(fisio init ${SHELL##*/})\"  to your shell rc so 'fp' can cd directly"
        cd "$pick" && exec "${SHELL:-bash}"
      else
        printf '%s\n' "$pick"
      fi ;;
  esac
}
