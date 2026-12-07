# bash completion for fisio
# Install: source completions/fisio.bash  (or via: eval "$(fisio init bash)")
# shellcheck shell=bash disable=SC2207
_fisio() {
  local cur prev cmd
  cur=${COMP_WORDS[COMP_CWORD]}
  prev=${COMP_WORDS[COMP_CWORD-1]}
  cmd=${COMP_WORDS[1]:-}

  local commands="check clean port project tidy install doctor config init menu version help"
  local global="-y --yes --no-color --color -h --help -V --version"

  if (( COMP_CWORD == 1 )); then
    COMPREPLY=($(compgen -W "$commands $global" -- "$cur"))
    return
  fi

  case "$cmd" in
    check | health | h)
      COMPREPLY=($(compgen -W "-w --watch -b --brief -j --json -n --top -p --processes -k --kill -f --force -h --help" -- "$cur")) ;;
    clean | c)
      case "$prev" in
        -o | --only | -s | --skip)
          COMPREPLY=($(compgen -W "trash thumbnails devcache apt journal snap docker node_modules brew browser" -- "$cur"))
          return ;;
      esac
      COMPREPLY=($(compgen -W "-n --dry-run -y --yes -a --all -o --only -s --skip -l --list -v --verbose -h --help" -- "$cur")) ;;
    port | ports | p)
      COMPREPLY=($(compgen -W "-k --kill -f --force -u --udp -b --free -h --help" -- "$cur")) ;;
    project | pr)
      COMPREPLY=($(compgen -W "-o --open -p --print -l --list -r --refresh -h --help" -- "$cur")) ;;
    tidy | r)
      case "$prev" in
        -d | --dir) COMPREPLY=($(compgen -d -- "$cur")); return ;;
        --schedule) COMPREPLY=($(compgen -W "install remove status" -- "$cur")); return ;;
      esac
      COMPREPLY=($(compgen -W "-n --dry-run -y --yes -d --dir -u --undo --old --schedule -v --verbose -h --help" -- "$cur")) ;;
    install | i)
      if [[ "$cur" == -* ]]; then COMPREPLY=($(compgen -W "-l --list -n --dry-run -y --yes -h --help" -- "$cur"))
      else COMPREPLY=($(compgen -f -- "$cur")); fi ;;
    config)
      if (( COMP_CWORD >= 3 )) && [[ "${COMP_WORDS[2]}" == project || "${COMP_WORDS[2]}" == edit ]]; then COMPREPLY=($(compgen -d -- "$cur"))
      else COMPREPLY=($(compgen -W "show project init path" -- "$cur")); fi ;;
    init) COMPREPLY=($(compgen -W "bash zsh" -- "$cur")) ;;
  esac
}
complete -F _fisio fisio
