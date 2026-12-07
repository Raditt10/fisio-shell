#!/usr/bin/env bash
#
# fisio installer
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
    *) die "Unknown option: $1" ;;
  esac
  shift
done

DEST="$PREFIX/share/fisio"
BIN_DIR="$PREFIX/bin"
MAN_DIR="$PREFIX/share/man/man1"
ZSH_COMP_DIR="$PREFIX/share/zsh/site-functions"
BASH_COMP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions"

printf '\n  %s%sfisio%s %s— installer%s\n\n' "$B" "$T" "$N" "$D" "$N"

[[ "$(uname -s)" == Linux ]] || die "fisio only supports Linux."
(( BASH_VERSINFO[0] >= 4 )) || die "Requires bash ≥ 4 (installed: $BASH_VERSION)."

# Source: this repo folder, or download from GitHub.
SRC=""
script_dir=$(cd -P "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [[ -n "$script_dir" && -f "$script_dir/lib/core.sh" && -f "$script_dir/bin/fisio" ]]; then
  SRC=$script_dir
else
  command -v git >/dev/null || die "git is required to download fisio."
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  say "Downloading fisio from GitHub…"
  git clone --quiet --depth 1 "$REPO_URL" "$TMP/fisio" || die "Failed to download $REPO_URL"
  SRC="$TMP/fisio"
fi

say "Installing to $DEST"
mkdir -p "$DEST" "$BIN_DIR" "$MAN_DIR" "$ZSH_COMP_DIR" "$BASH_COMP_DIR"
rm -rf "${DEST:?}/bin" "${DEST:?}/lib" "${DEST:?}/completions"
cp -R "$SRC/bin" "$SRC/lib" "$SRC/completions" "$DEST/"
chmod +x "$DEST/bin/fisio"
ln -sfn "$DEST/bin/fisio" "$BIN_DIR/fisio"
ok "Command: $BIN_DIR/fisio"

cp "$SRC/completions/fisio.bash" "$BASH_COMP_DIR/fisio"
cp "$SRC/completions/_fisio" "$ZSH_COMP_DIR/_fisio"
ok "bash & zsh completion"

if [[ -f "$SRC/docs/fisio.1" ]]; then
  cp "$SRC/docs/fisio.1" "$MAN_DIR/fisio.1"
  ok "Man page: man fisio"
fi

# Shell integration (fp function + completion)
shell_name=${SHELL##*/}
rc=""
case "$shell_name" in
  zsh) rc="$HOME/.zshrc" ;;
  bash) rc="$HOME/.bashrc" ;;
esac
line="eval \"\$(fisio init $shell_name)\"  # fisio"
if [[ -n "$rc" ]]; then
  if grep -q 'fisio init' "$rc" 2>/dev/null; then
    ok "Shell integration already in $rc"
  else
    if [[ "$MODIFY_RC" == ask ]]; then
      if [[ -r /dev/tty ]]; then
        printf '  %s?%s Add shell integration (fp command) to %s? [Y/n] ' "$T" "$N" "$rc"
        read -r reply </dev/tty || reply=n
        [[ "${reply:-y}" =~ ^[Yy] ]] && MODIFY_RC=yes || MODIFY_RC=no
      else
        MODIFY_RC=no
      fi
    fi
    if [[ "$MODIFY_RC" == yes ]]; then
      printf '\n%s\n' "$line" >>"$rc"
      ok "Shell integration added to $rc"
    else
      warn "Skipped shell integration. Add it to $rc manually:"
      printf '      %s\n' "$line"
    fi
  fi
fi

case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) warn "$BIN_DIR is not on PATH. Add:  export PATH=\"$BIN_DIR:\$PATH\"" ;;
esac

printf '\n  %s✨ fisio %s installed!%s\n' "$B$G" "$("$DEST/bin/fisio" --version | awk '{print $2}')" "$N"
printf '  %sOpen a new terminal, then try:%s %sfisio%s  ·  %sfisio check%s  ·  %sfisio doctor%s\n\n' \
  "$D" "$N" "$B" "$N" "$B" "$N" "$B" "$N"
