#!/usr/bin/env bash
#
# Pencopot fisio
#
#   ./uninstall.sh [--prefix DIR] [--purge]
#
#   --purge  juga hapus konfigurasi, cache, log perapian & jadwal otomatis
#
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local}"
PURGE=0
while (( $# )); do
  case "$1" in
    --prefix) PREFIX=${2:?}; shift ;;
    --purge) PURGE=1 ;;
    -h | --help) sed -n '3,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opsi tidak dikenal: $1" >&2; exit 1 ;;
  esac
  shift
done

if [[ -t 1 ]]; then G=$'\e[38;5;78m' N=$'\e[0m'; else G='' N=''; fi
ok() { printf '  %s✔%s %s\n' "$G" "$N" "$*"; }

if command -v systemctl >/dev/null && systemctl --user is-enabled fisio-rapikan.timer >/dev/null 2>&1; then
  systemctl --user disable --now fisio-rapikan.timer >/dev/null 2>&1 || true
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/fisio-rapikan."{service,timer}
  systemctl --user daemon-reload || true
  ok "Jadwal rapikan otomatis dihapus"
fi

rm -f "$PREFIX/bin/fisio"
rm -rf "$PREFIX/share/fisio"
rm -f "$PREFIX/share/man/man1/fisio.1" "$PREFIX/share/zsh/site-functions/_fisio"
rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/fisio"
ok "Berkas program dihapus"

for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
  if [[ -f "$rc" ]] && grep -q 'fisio init' "$rc"; then
    cp "$rc" "$rc.fisio-backup"
    grep -v 'fisio init' "$rc.fisio-backup" >"$rc"
    ok "Integrasi shell dihapus dari $rc (cadangan: $rc.fisio-backup)"
  fi
done

if (( PURGE )); then
  rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/fisio" "${XDG_STATE_HOME:-$HOME/.local/state}/fisio" \
    "${XDG_CACHE_HOME:-$HOME/.cache}/fisio"
  ok "Konfigurasi, cache & riwayat dihapus"
fi

printf '\n  fisio sudah dicopot. Sampai jumpa! 👋\n\n'
