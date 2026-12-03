#!/usr/bin/env bash
#
# Pemasang fisio
#
#   curl -fsSL https://raw.githubusercontent.com/Raditt10/fisio/main/install.sh | bash
#   ./install.sh [--prefix DIR] [--no-modify-rc] [--yes]
#
set -euo pipefail

REPO_URL="https://github.com/Raditt10/fisio.git"
PREFIX="${PREFIX:-$HOME/.local}"
MODIFY_RC=ask

if [[ -t 1 ]]; then
  B=$'\e[1m' G=$'\e[38;5;78m' T=$'\e[38;5;43m' Y=$'\e[38;5;221m' R=$'\e[38;5;203m' D=$'\e[38;5;244m' N=$'\e[0m'
else
  B='' G='' T='' Y='' R='' D='' N=''
fi
say()  { printf '  %s›%s %s\n' "$T" "$N" "$*"; }
ok()   { printf '  %s✔%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
die()  { printf '  %s✘%s %s\n' "$R" "$N" "$*" >&2; exit 1; }

while (( $# )); do
  case "$1" in
    --prefix) PREFIX=${2:?}; shift ;;
    --no-modify-rc) MODIFY_RC=no ;;
    -y | --yes) MODIFY_RC=yes ;;
    -h | --help)
      sed -n '3,7p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) die "Opsi tidak dikenal: $1" ;;
  esac
  shift
done

DEST="$PREFIX/share/fisio"
BIN_DIR="$PREFIX/bin"
MAN_DIR="$PREFIX/share/man/man1"
ZSH_COMP_DIR="$PREFIX/share/zsh/site-functions"
BASH_COMP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions"

printf '\n  %s%sfisio%s %s— pemasang%s\n\n' "$B" "$T" "$N" "$D" "$N"

[[ "$(uname -s)" == Linux ]] || die "fisio hanya mendukung Linux."
(( BASH_VERSINFO[0] >= 4 )) || die "Butuh bash ≥ 4 (terpasang: $BASH_VERSION)."

# Sumber: folder repo ini, atau unduh dari GitHub.
SRC=""
script_dir=$(cd -P "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [[ -n "$script_dir" && -f "$script_dir/lib/core.sh" && -f "$script_dir/bin/fisio" ]]; then
  SRC=$script_dir
else
  command -v git >/dev/null || die "git dibutuhkan untuk mengunduh fisio."
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  say "Mengunduh fisio dari GitHub…"
  git clone --quiet --depth 1 "$REPO_URL" "$TMP/fisio" || die "Gagal mengunduh $REPO_URL"
  SRC="$TMP/fisio"
fi

say "Memasang ke $DEST"
mkdir -p "$DEST" "$BIN_DIR" "$MAN_DIR" "$ZSH_COMP_DIR" "$BASH_COMP_DIR"
rm -rf "${DEST:?}/bin" "${DEST:?}/lib" "${DEST:?}/completions"
cp -R "$SRC/bin" "$SRC/lib" "$SRC/completions" "$DEST/"
cp "$SRC/LICENSE" "$DEST/" 2>/dev/null || true
chmod +x "$DEST/bin/fisio"
ln -sfn "$DEST/bin/fisio" "$BIN_DIR/fisio"
ok "Perintah: $BIN_DIR/fisio"

cp "$SRC/completions/fisio.bash" "$BASH_COMP_DIR/fisio"
cp "$SRC/completions/_fisio" "$ZSH_COMP_DIR/_fisio"
ok "Pelengkapan bash & zsh"

if [[ -f "$SRC/docs/fisio.1" ]]; then
  cp "$SRC/docs/fisio.1" "$MAN_DIR/fisio.1"
  ok "Halaman manual: man fisio"
fi

# Integrasi shell (fungsi fp + pelengkapan)
shell_name=${SHELL##*/}
rc=""
case "$shell_name" in
  zsh) rc="$HOME/.zshrc" ;;
  bash) rc="$HOME/.bashrc" ;;
esac
line="eval \"\$(fisio init $shell_name)\"  # fisio"
if [[ -n "$rc" ]]; then
  if grep -q 'fisio init' "$rc" 2>/dev/null; then
    ok "Integrasi shell sudah ada di $rc"
  else
    if [[ "$MODIFY_RC" == ask ]]; then
      if [[ -r /dev/tty ]]; then
        printf '  %s?%s Tambahkan integrasi shell (perintah fp) ke %s? [Y/n] ' "$T" "$N" "$rc"
        read -r reply </dev/tty || reply=n
        [[ "${reply:-y}" =~ ^[YyJj] ]] && MODIFY_RC=yes || MODIFY_RC=no
      else
        MODIFY_RC=no
      fi
    fi
    if [[ "$MODIFY_RC" == yes ]]; then
      printf '\n%s\n' "$line" >>"$rc"
      ok "Integrasi shell ditambahkan ke $rc"
    else
      warn "Lewati integrasi shell. Tambahkan manual ke $rc:"
      printf '      %s\n' "$line"
    fi
  fi
fi

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) warn "$BIN_DIR belum ada di PATH. Tambahkan:  export PATH=\"$BIN_DIR:\$PATH\"" ;;
esac

printf '\n  %s✨ fisio %s terpasang!%s\n' "$B$G" "$("$DEST/bin/fisio" --version | awk '{print $2}')" "$N"
printf '  %sBuka terminal baru, lalu coba:%s %sfisio%s  ·  %sfisio sehat%s  ·  %sfisio doctor%s\n\n' \
  "$D" "$N" "$B" "$N" "$B" "$N" "$B" "$N"
