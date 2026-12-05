# shellcheck shell=bash
# fisio — komponen tampilan: judul, bar, tabel, pemilih.

# Logo blok "FISIO" dengan garis denyut. Gradasi teal → hijau.
fisio::ui::logo() {
  local -a lines=(
    "  ▗▄▄▄▖▗▄▄▄▖ ▗▄▄▖▗▄▄▄▖ ▗▄▖ "
    "  ▐▌     █  ▐▌     █  ▐▌ ▐▌"
    "  ▐▛▀▀▘  █   ▝▀▚▖  █  ▐▌ ▐▌"
    "  ▐▌   ▗▄█▄▖▗▄▄▞▘▗▄█▄▖▝▚▄▞▘"
  )
  local -a pulse=(
    "            "
    "     ╱╲     "
    "──╮ ╱  ╲ ╭──"
    "  ╰╯    ╲╯  "
  )
  local -a grad=(43 43 79 78)
  local i c
  for i in "${!lines[@]}"; do
    if fisio::use_color; then c=$'\e[38;5;'"${grad[$i]}"'m'; else c=''; fi
    printf '%s%s%s  %s%s%s\n' "$c$C_BOLD" "${lines[$i]}" "$C_RESET" "$C_GRAY" "${pulse[$i]}" "$C_RESET"
  done
}

# Baris judul perintah:  ◆ fisio cek · info · info
fisio::ui::header() {
  local title=$1; shift
  local meta="" m
  for m in "$@"; do meta+="${C_GRAY} · ${C_RESET}${C_DIM}${m}${C_RESET}"; done
  printf '\n  %s◆%s %sfisio%s %s%s%s%s\n\n' \
    "$C_TEAL" "$C_RESET" "$C_BOLD" "$C_RESET" "$C_TEAL$C_BOLD" "$title" "$C_RESET" "$meta"
}

# Judul bagian dengan garis tipis.
fisio::ui::section() {
  local title=$1 width rule
  width=$(fisio::term_width)
  local n=$(( width - ${#title} - 6 ))
  (( n < 4 )) && n=4
  printf -v rule '%*s' "$n" ''
  rule=${rule// /─}
  printf '\n  %s%s%s %s%s%s\n' "$C_BOLD$C_WHITE" "$title" "$C_RESET" "$C_GRAY$C_DIM" "$rule" "$C_RESET"
}

# fisio::ui::bar <persen> [lebar] [warna]
fisio::ui::bar() {
  local pct=${1:-0} width=${2:-20} color=${3:-$C_TEAL}
  (( pct < 0 )) && pct=0
  (( pct > 100 )) && pct=100
  local fill=$(( (pct * width + 50) / 100 ))
  local empty=$(( width - fill ))
  local a b
  printf -v a '%*s' "$fill" ''
  printf -v b '%*s' "$empty" ''
  printf '%s%s%s%s%s%s' "$color" "${a// /█}" "$C_RESET" "$C_GRAY$C_DIM" "${b// /░}" "$C_RESET"
}

# Cetak teks dengan padding kanan memperhitungkan kode ANSI.
fisio::ui::pad() {
  local text=$1 width=$2 plain
  plain=$(printf '%s' "$text" | fisio::strip_ansi)
  local n=$(( width - ${#plain} ))
  (( n < 0 )) && n=0
  printf '%s%*s' "$text" "$n" ''
}

# Badge kecil berwarna:  fisio::ui::badge teks warna
fisio::ui::badge() {
  printf '%s%s%s' "$2" "$1" "$C_RESET"
}

# Pemilih interaktif. Item berupa "tampilan<TAB>nilai" (atau teks biasa).
# Nilai pilihan dicetak ke stdout. Memakai fzf bila ada, jika tidak pemilih panah ↑/↓
# (menu bernomor hanya untuk terminal tanpa dukungan kursor).
# fisio::ui::choose "Judul" [--preview CMD] [--query Q] -- item...
fisio::ui::choose() {
  local title=$1; shift
  local preview="" query=""
  while [[ "${1:-}" == --* && "${1:-}" != -- ]]; do
    case "$1" in
      --preview) preview=$2 ;;
      --query) query=$2 ;;
    esac
    shift 2
  done
  [[ "${1:-}" == -- ]] && shift
  local -a items=("$@")
  (( ${#items[@]} > 0 )) || return 1

  if fisio::has fzf && [[ "${FISIO_NO_FZF:-0}" != 1 ]]; then
    local -a opts=(--ansi --height=70% --layout=reverse --border=rounded --info=inline
      --delimiter=$'\t' --with-nth=1 --query="$query"
      --prompt="$title › " --pointer="▶" --marker="✓"
      --color="prompt:43,pointer:43,hl:78,hl+:78,border:240,header:244,info:244")
    [[ -n "$preview" ]] && opts+=(--preview="$preview" --preview-window=right:45%:wrap)
    local out
    out=$(printf '%s\n' "${items[@]}" | fzf "${opts[@]}") || return 1
    if [[ "$out" == *$'\t'* ]]; then printf '%s\n' "${out#*$'\t'}"; else printf '%s\n' "$out"; fi
    return
  fi

  if [[ -t 2 && "${TERM:-dumb}" != dumb ]]; then
    fisio::ui::_arrow_choose "$title" "${items[@]}"
    return
  fi

  local i reply it
  {
    printf '\n  %s%s%s\n\n' "$C_BOLD" "$title" "$C_RESET"
    for i in "${!items[@]}"; do
      it=${items[$i]%%$'\t'*}
      printf '  %s%3d%s  %s\n' "$C_TEAL" "$((i + 1))" "$C_RESET" "$it"
    done
    printf '\n  %sPilih nomor (Enter untuk batal):%s ' "$C_GRAY" "$C_RESET"
  } >&2
  read -r reply </dev/tty || return 1
  [[ "$reply" =~ ^[0-9]+$ ]] || return 1
  (( reply >= 1 && reply <= ${#items[@]} )) || return 1
  it=${items[$((reply - 1))]}
  printf '%s\n' "${it#*$'\t'}"
}

# Pemilih panah: ↑/↓ atau j/k memindah, Enter memilih, Esc/q batal.
# Berjalan di subshell agar trap pemulih kursor tidak bocor ke pemanggil.
# FISIO_TTY: sumber tombol (bawaan /dev/tty; test memakai file berisi tombol).
fisio::ui::_arrow_choose() (
  local title=$1; shift
  local -a items=("$@")
  local n=${#items[@]} sel=0 top=0 rows key rest i it tty=${FISIO_TTY:-/dev/tty} drawn=0
  rows=$(( $(tput lines 2>/dev/null || echo 24) - 8 ))
  (( rows > 15 )) && rows=15
  (( rows > n )) && rows=$n
  (( rows < 1 )) && rows=1
  # Sembunyikan kursor & matikan pembungkusan baris (baris panjang dipotong, bukan turun).
  trap 'printf "\e[?25h\e[?7h" >&2' EXIT
  trap 'exit 130' INT
  exec 3<"$tty" || exit 1
  printf '\n  %s%s%s\n\n\e[?25l\e[?7l' "$C_BOLD" "$title" "$C_RESET" >&2

  _draw() {
    (( drawn )) && printf '\e[%dA' $((rows + 2)) >&2
    drawn=1
    for ((i = top; i < top + rows; i++)); do
      it=${items[i]%%$'\t'*}
      if (( i == sel )); then printf '\e[2K  %s› %s%s\n' "$C_TEAL$C_BOLD" "$it" "$C_RESET" >&2
      else printf '\e[2K    %s%s%s\n' "$C_GRAY" "$it" "$C_RESET" >&2; fi
    done
    local pos=""
    (( n > rows )) && pos=" · $((sel + 1))/$n"
    printf '\e[2K\n\e[2K  %s↑↓ pilih · Enter buka · Esc batal%s%s\n' "$C_GRAY" "$pos" "$C_RESET" >&2
  }
  # Ringkas jadi satu baris "Judul › pilihan" setelah selesai.
  _done() {
    printf '\e[%dA\r\e[J  %s%s%s' $((rows + 4)) "$C_BOLD" "$title" "$C_RESET" >&2
    local label=${1:-}
    label=${label#"${label%%[! ]*}"} label=${label%%  *}  # kolom pertama saja
    [[ -n "$label" ]] && printf '  %s›%s %s%s' "$C_TEAL" "$C_RESET" "$label" "$C_RESET" >&2
    printf '\n' >&2
  }

  while :; do
    _draw
    IFS= read -rsn1 -u 3 key || { _done; exit 1; }
    case "$key" in
      $'\e')
        IFS= read -rsn2 -t 0.05 -u 3 rest || rest=""
        case "$rest" in
          '[A' | OA) key=k ;;
          '[B' | OB) key=j ;;
          *) _done; exit 1 ;;  # Esc saja
        esac ;;
      "") it=${items[sel]}; _done "${it%%$'\t'*}"; printf '%s\n' "${it#*$'\t'}"; exit 0 ;;
      q | Q) _done; exit 1 ;;
    esac
    case "$key" in
      k) sel=$(( (sel - 1 + n) % n )) ;;
      j) sel=$(( (sel + 1) % n )) ;;
    esac
    (( sel < top )) && top=$sel
    (( sel >= top + rows )) && top=$(( sel - rows + 1 ))
  done
)

# Spinner sederhana untuk proses panjang:  fisio::ui::spin "pesan" perintah...
fisio::ui::spin() {
  local msg=$1; shift
  if ! fisio::use_color || [[ ! -t 2 ]]; then "$@"; return; fi
  "$@" &
  local pid=$! i=0 frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  while kill -0 "$pid" 2>/dev/null; do
    printf '\r  %s%s%s %s' "$C_TEAL" "${frames:i++%${#frames}:1}" "$C_RESET" "$msg" >&2
    sleep 0.08
  done
  printf '\r\e[K' >&2
  wait "$pid"
}
