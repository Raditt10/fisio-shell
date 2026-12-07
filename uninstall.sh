#!/usr/bin/env bash
#
# fisio uninstaller
#
#   ./uninstall.sh [--prefix DIR] [--purge]
#
#   --purge  also remove config, cache and tidy history
#
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local}"
PURGE=0
while (( $# )); do
  case "$1" in
    --prefix) PREFIX=${2:?}; shift ;;
    --purge) PURGE=1 ;;
    -h | --help) sed -n '3,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

if [[ -t 1 ]]; then G=$'\e[38;5;78m' N=$'\e[0m'; else G='' N=''; fi
ok() { printf '  %s✔%s %s\n' "$G" "$N" "$*"; }

# fisio-rapikan: timer name used by older versions.
for unit in fisio-tidy fisio-rapikan; do
  if command -v systemctl >/dev/null && systemctl --user is-enabled "$unit.timer" >/dev/null 2>&1; then
    systemctl --user disable --now "$unit.timer" >/dev/null 2>&1 || true
    rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$unit."{service,timer}
    systemctl --user daemon-reload || true
    ok "Scheduled tidy removed"
  fi
done

rm -f "$PREFIX/bin/fisio"
rm -rf "$PREFIX/share/fisio"
rm -f "$PREFIX/share/man/man1/fisio.1" "$PREFIX/share/zsh/site-functions/_fisio"
rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/fisio"
ok "Program files removed"

for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
  if [[ -f "$rc" ]] && grep -q 'fisio init' "$rc"; then
    cp "$rc" "$rc.fisio-backup"
    grep -v 'fisio init' "$rc.fisio-backup" >"$rc"
    ok "Shell integration removed from $rc (backup: $rc.fisio-backup)"
  fi
done

if (( PURGE )); then
  rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/fisio" "${XDG_STATE_HOME:-$HOME/.local/state}/fisio" \
    "${XDG_CACHE_HOME:-$HOME/.cache}/fisio"
  ok "Config, cache & history removed"
fi

printf '\n  fisio has been uninstalled. See you! 👋\n\n'
