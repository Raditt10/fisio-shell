# shellcheck shell=bash
# fisio proyek — temukan & lompat ke folder proyek.

fisio::proyek::help() {
  cat <<EOF
${C_BOLD}fisio proyek${C_RESET} — cari dan lompat ke folder proyek

fisio memindai folder di FISIO_PROJECT_DIRS untuk mencari repositori git dan
proyek (package.json, go.mod, Cargo.toml, pyproject.toml, composer.json, …).
Proyek yang baru kamu buka muncul paling atas (★).

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio proyek [KATA] [opsi]
  fp [KATA]                     ${C_GRAY}# dengan integrasi shell: langsung cd${C_RESET}

${C_BOLD}OPSI${C_RESET}
  -o, --buka, --open       Buka proyek terpilih di editor (FISIO_EDITOR / \$EDITOR / code)
  -p, --cetak, --print     Cetak path proyek saja (dipakai oleh fungsi fp)
  -l, --daftar, --list     Tampilkan semua proyek dalam tabel
  -r, --segarkan           Pindai ulang (abaikan cache 10 menit)
  -h, --help               Tampilkan bantuan ini

${C_BOLD}INTEGRASI SHELL${C_RESET}
  Proses anak tidak bisa mengubah folder shell induk. Tambahkan baris ini ke
  ~/.zshrc atau ~/.bashrc agar perintah ${C_BOLD}fp${C_RESET} bisa langsung cd:

    eval "\$(fisio init zsh)"     ${C_GRAY}# atau: fisio init bash${C_RESET}

  Tanpa integrasi, fisio membuka shell baru di folder proyek (ketik exit untuk kembali).

${C_BOLD}CONTOH${C_RESET}
  fp                       ${C_GRAY}# pilih proyek, lalu cd${C_RESET}
  fp api                   ${C_GRAY}# saring berdasarkan nama; jika hanya satu, langsung cd${C_RESET}
  fisio proyek web --buka  ${C_GRAY}# buka proyek "web" di editor${C_RESET}
EOF
}

FISIO_PROYEK_MARKERS=(
  package.json go.mod Cargo.toml pyproject.toml requirements.txt setup.py composer.json
  pom.xml build.gradle build.gradle.kts Gemfile pubspec.yaml deno.json CMakeLists.txt
  mix.exs Makefile docker-compose.yml compose.yaml
)

# Pindai dan cetak daftar path proyek (satu per baris), tanpa duplikat/sarang.
fisio::proyek::scan() {
  local -a roots=() d name_expr=()
  for d in "${FISIO_PROJECT_DIRS[@]}"; do [[ -d "$d" ]] && roots+=("${d%/}"); done
  (( ${#roots[@]} )) || return 0
  local m first=1
  for m in "${FISIO_PROYEK_MARKERS[@]}"; do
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
      # buang folder yang bersarang di dalam proyek lain
      { if (last != "" && index($0, last "/") == 1) next; print; last = $0 }'
}

fisio::proyek::_cache_file() {
  local key
  key=$(printf '%s\n' "$FISIO_PROJECT_DEPTH" "${FISIO_PROJECT_DIRS[@]}" | cksum | cut -d' ' -f1)
  echo "$FISIO_CACHE_DIR/proyek-$key.list"
}
fisio::proyek::_recent_file() { echo "$FISIO_STATE_DIR/proyek-terakhir"; }

fisio::proyek::list_cached() {
  local refresh=${1:-0} cache age now
  cache=$(fisio::proyek::_cache_file)
  if (( ! refresh )) && [[ -s "$cache" ]]; then
    now=$(date +%s)
    age=$(( now - $(stat -c %Y "$cache" 2>/dev/null || echo 0) ))
    if (( age < 600 )); then cat "$cache"; return; fi
  fi
  fisio::proyek::scan | tee "$cache.tmp" && mv -f "$cache.tmp" "$cache"
}

fisio::proyek::type() {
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

fisio::proyek::branch() {
  local head
  [[ -f "$1/.git/HEAD" ]] || return 0
  head=$(<"$1/.git/HEAD")
  if [[ "$head" == "ref: refs/heads/"* ]]; then echo "${head#ref: refs/heads/}"; else echo "${head:0:7}"; fi
}

fisio::proyek::type_color() {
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

fisio::proyek::remember() {
  local f p=$1
  f=$(fisio::proyek::_recent_file)
  mkdir -p "$(dirname "$f")"
  { printf '%s\t%s\n' "$(date +%s)" "$p"; cat "$f" 2>/dev/null; } |
    awk -F'\t' '!seen[$2]++' | head -n 50 >"$f.tmp"
  mv -f "$f.tmp" "$f"
}

# Urutkan: yang baru dibuka dulu, lalu alfabetis berdasarkan nama folder.
fisio::proyek::sorted() {
  local refresh=$1 recent
  recent=$(fisio::proyek::_recent_file)
  fisio::proyek::list_cached "$refresh" |
    awk -F'\t' -v rf="$recent" '
      BEGIN { while ((getline l < rf) > 0) { split(l, a, "\t"); if (!(a[2] in rank)) rank[a[2]] = ++n } }
      {
        name = $0; sub(/.*\//, "", name)
        if ($0 in rank) printf "0\t%05d\t%s\t%s\n", rank[$0], tolower(name), $0
        else printf "1\t00000\t%s\t%s\n", tolower(name), $0
      }' | sort -t$'\t' -k1,1 -k2,2n -k3,3 | cut -f4 | awk 'NF'
}

# Baris tampilan: "★ nama   Tipe · cabang   ~/path<TAB>path"
fisio::proyek::rows() {
  local refresh=$1 query=${2:-} p name type branch star rel tc recent_set
  recent_set=$(cut -f2 "$(fisio::proyek::_recent_file)" 2>/dev/null | head -n 10)
  while IFS= read -r p; do
    [[ -d "$p" ]] || continue
    name=${p##*/}
    if [[ -n "$query" ]]; then
      [[ "${p,,}" == *"${query,,}"* ]] || continue
    fi
    type=$(fisio::proyek::type "$p")
    branch=$(fisio::proyek::branch "$p")
    star=" "
    grep -qxF -- "$p" <<<"$recent_set" && star="${C_YELLOW}★${C_RESET}"
    rel=${p/#$HOME/\~}
    tc=$(fisio::proyek::type_color "$type")
    (( ${#name} > 26 )) && name="${name:0:25}…"
    (( ${#branch} > 13 )) && branch="${branch:0:12}…"
    printf '%s %s%-26s%s %s%-8s%s %s%-14s%s %s%s%s\t%s\n' "$star" "$C_BOLD" "$name" "$C_RESET" \
      "$tc" "$type" "$C_RESET" "$C_GRAY" "${branch:+ $branch}" "$C_RESET" "$C_DIM" "$rel" "$C_RESET" "$p"
  done < <(fisio::proyek::sorted "$refresh")
}

fisio::proyek::open_editor() {
  local p=$1 ed=${FISIO_EDITOR:-}
  if [[ -z "$ed" ]]; then
    for ed in code codium cursor zed subl nvim vim nano; do fisio::has "$ed" && break; done
  fi
  fisio::has "${ed%% *}" || fisio::die "Editor tidak ditemukan. Atur FISIO_EDITOR di 'fisio config edit'."
  fisio::ok "Membuka ${p/#$HOME/\~} di ${ed%% *}"
  case "${ed%% *}" in
    vim | nvim | vi | nano | micro | hx | helix | emacs)
      (cd "$p" && $ed .) ;;
    *)
      # shellcheck disable=SC2086
      (cd "$p" && nohup $ed "$p" >/dev/null 2>&1 &) ;;
  esac
}

fisio::proyek::table() {
  local refresh=$1 query=$2 line count=0
  local -a rows=()
  mapfile -t rows < <(fisio::proyek::rows "$refresh" "$query")
  count=${#rows[@]}
  fisio::ui::header "proyek" "$count proyek ditemukan"
  for line in "${rows[@]}"; do printf '  %s\n' "${line%%$'\t'*}"; done
  echo
  (( count )) || fisio::hint "Tidak ada proyek. Atur folder pindaian: fisio config edit (FISIO_PROJECT_DIRS)"
  fisio::hint "Folder yang dipindai: ${FISIO_PROJECT_DIRS[*]/#$HOME/\~}"
  echo
}

fisio::cmd::proyek() {
  local action=auto refresh=0 query=""
  while (( $# )); do
    case "$1" in
      -o | --buka | --open) action=open ;;
      -p | --cetak | --print) action=print ;;
      -l | --daftar | --list) action=list ;;
      -r | --segarkan | --refresh) refresh=1 ;;
      -h | --help) fisio::proyek::help; return ;;
      -*) fisio::die "Opsi tidak dikenal: $1 (lihat 'fisio proyek --help')" ;;
      *) query=${query:+$query }$1 ;;
    esac
    shift
  done

  if [[ "$action" == list ]]; then fisio::proyek::table "$refresh" "$query"; return; fi

  local -a rows=()
  mapfile -t rows < <(fisio::proyek::rows "$refresh" "$query")
  if (( ${#rows[@]} == 0 )); then
    if [[ -n "$query" ]]; then fisio::error "Tidak ada proyek yang cocok dengan '$query'."
    else fisio::error "Tidak ada proyek ditemukan di: ${FISIO_PROJECT_DIRS[*]/#$HOME/\~}"
    fi
    fisio::hint "Atur folder pindaian dengan: fisio config edit  (FISIO_PROJECT_DIRS)"
    return 1
  fi

  local pick
  if (( ${#rows[@]} == 1 )) && [[ -n "$query" ]]; then
    pick=${rows[0]#*$'\t'}
  else
    fisio::is_tty || [[ -t 2 ]] || fisio::die "Butuh terminal interaktif untuk memilih proyek."
    # Menu bernomor tanpa fzf: saring dulu bila daftarnya panjang
    if ! fisio::has fzf && (( ${#rows[@]} > 30 )) && [[ -z "$query" ]]; then
      local q
      printf '  %s?%s Ada %d proyek. Ketik kata kunci untuk menyaring (Enter = tampilkan semua): ' \
        "$C_MAGENTA" "$C_RESET" "${#rows[@]}" >&2
      read -r q </dev/tty || q=""
      [[ -n "$q" ]] && mapfile -t rows < <(fisio::proyek::rows 0 "$q")
    fi
    local preview="git -C {2} log --oneline --color=always -8 2>/dev/null; echo; ls -A --color=always {2}"
    pick=$(fisio::ui::choose "Proyek" --preview "$preview" --query "" -- "${rows[@]}") || return 130
  fi
  [[ -n "$pick" && -d "$pick" ]] || return 1
  fisio::proyek::remember "$pick"

  case "$action" in
    print) printf '%s\n' "$pick" ;;
    open) fisio::proyek::open_editor "$pick" ;;
    auto)
      if [[ -t 1 ]]; then
        fisio::ok "Masuk ke ${pick/#$HOME/\~}  ${C_GRAY}(ketik exit untuk kembali)${C_RESET}"
        fisio::hint "Tip: tambahkan  eval \"\$(fisio init ${SHELL##*/})\"  ke rc shell agar 'fp' langsung cd"
        cd "$pick" && exec "${SHELL:-bash}"
      else
        printf '%s\n' "$pick"
      fi ;;
  esac
}
