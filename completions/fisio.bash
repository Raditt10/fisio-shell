# Pelengkapan bash untuk fisio
# Pasang: source completions/fisio.bash  (atau lewat: eval "$(fisio init bash)")
# shellcheck shell=bash disable=SC2207
_fisio() {
  local cur prev cmd
  cur=${COMP_WORDS[COMP_CWORD]}
  prev=${COMP_WORDS[COMP_CWORD-1]}
  cmd=${COMP_WORDS[1]:-}

  local commands="sehat bersih port proyek rapikan doctor config init version help"
  local global="-y --yes --no-color -h --help -V --version"

  if (( COMP_CWORD == 1 )); then
    COMPREPLY=($(compgen -W "$commands $global" -- "$cur"))
    return
  fi

  case "$cmd" in
    sehat | health)
      COMPREPLY=($(compgen -W "-w --pantau -r --ringkas -j --json -n --top -h --help" -- "$cur")) ;;
    bersih | clean)
      case "$prev" in
        -o | --hanya | --only | -s | --lewati | --skip)
          COMPREPLY=($(compgen -W "trash thumbnails devcache apt journal snap docker node_modules brew browser" -- "$cur"))
          return ;;
      esac
      COMPREPLY=($(compgen -W "-n --uji -y --yes -a --semua -o --hanya -s --lewati -l --daftar -v --detail -h --help" -- "$cur")) ;;
    port | ports)
      COMPREPLY=($(compgen -W "-k --matikan -f --paksa -u --udp -b --bebas -h --help" -- "$cur")) ;;
    proyek | project)
      COMPREPLY=($(compgen -W "-o --buka -p --cetak -l --daftar -r --segarkan -h --help" -- "$cur")) ;;
    rapikan | tidy)
      case "$prev" in
        -d | --folder | --dir) COMPREPLY=($(compgen -d -- "$cur")); return ;;
        --jadwal | --schedule) COMPREPLY=($(compgen -W "pasang hapus status" -- "$cur")); return ;;
      esac
      COMPREPLY=($(compgen -W "-n --uji -y --yes -d --folder -u --batal --lama --jadwal -v --detail -h --help" -- "$cur")) ;;
    config) COMPREPLY=($(compgen -W "show init edit path" -- "$cur")) ;;
    init) COMPREPLY=($(compgen -W "bash zsh" -- "$cur")) ;;
  esac
}
complete -F _fisio fisio
