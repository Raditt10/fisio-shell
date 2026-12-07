# shellcheck shell=bash
# fisio — main dispatcher, help, interactive menu, doctor, config, init.

fisio::help() {
  fisio::ui::logo
  cat <<EOF

  ${C_GRAY}Take care of your Linux system from the terminal · v${FISIO_VERSION}${C_RESET}

${C_BOLD}USAGE${C_RESET}
  fisio [command] [options]

${C_BOLD}COMMANDS${C_RESET}
  ${C_TEAL}check${C_RESET}     Monitor CPU, RAM, temperature, disk, battery; view & stop processes
  ${C_TEAL}clean${C_RESET}     Clean caches, logs, Trash, Docker, snaps & old node_modules
  ${C_TEAL}port${C_RESET}      See who is using a port and stop the process
  ${C_TEAL}project${C_RESET}   Find & jump to project folders with fuzzy search
  ${C_TEAL}tidy${C_RESET}      Sort the Downloads folder by file type (undoable)
  ${C_TEAL}install${C_RESET}   Install apps from downloads: .deb .rpm .AppImage flatpak snap

  ${C_TEAL}doctor${C_RESET}              Check dependencies & installation
  ${C_TEAL}config${C_RESET} [project]    Set project folders & view configuration
  ${C_TEAL}init${C_RESET} <bash|zsh>     Print shell integration (${C_BOLD}fp${C_RESET} function & completion)
  ${C_TEAL}version${C_RESET}             Show version

${C_BOLD}GLOBAL OPTIONS${C_RESET}
  -y, --yes        Answer "yes" to all confirmations
  --no-color       Disable colors (NO_COLOR is honored too)
  -h, --help       Show help
  -V, --version    Show version

  Run ${C_BOLD}fisio${C_RESET} with no arguments for the interactive menu.
  Help for a command: ${C_BOLD}fisio <command> --help${C_RESET}
  Full documentation: ${C_BLUE}https://github.com/Raditt10/fisio${C_RESET}

EOF
}

fisio::version() { printf 'fisio %s\n' "$FISIO_VERSION"; }

# ---------------------------------------------------------------------------
# Interactive menu
# ---------------------------------------------------------------------------

fisio::menu() {
  local status
  echo
  fisio::ui::logo
  printf '\n  %sTake care of your Linux system from the terminal%s  %sv%s%s\n' "$C_GRAY" "$C_RESET" "$C_DIM" "$FISIO_VERSION" "$C_RESET"
  status=$(FISIO_COLOR=never fisio::cmd::check --brief 2>/dev/null)
  printf '  %s●%s %s\n' "$C_GREEN" "$C_RESET" "$status"

  local -a items=(
    "check     Check health & processes"
    "clean     Clean up junk files"
    "port      Manage ports in use"
    "project   Jump to a project folder"
    "tidy      Tidy the Downloads folder"
    "install   Install apps from downloads"
    "doctor    Check the fisio installation"
  )
  if ! fisio::is_tty; then
    echo
    local it
    for it in "${items[@]}"; do printf '  %s›%s %s\n' "$C_TEAL" "$C_RESET" "$it"; done
    echo
    return
  fi
  items+=("quit      Close fisio")

  # Loop: after a command finishes, return to the menu.
  # Each command runs in a subshell, so `exit`/`fisio::die` inside it
  # and Ctrl+C only stop that command, not the menu.
  local pick reply
  while :; do
    pick=$(fisio::ui::choose "What would you like to do today?" -- "${items[@]}") || break
    pick=${pick%% *}
    [[ "$pick" == quit ]] && break
    echo
    trap ':' INT
    ( fisio::dispatch "$pick" )
    trap - INT
    printf '\n  %sEnter to return to the menu · q to quit%s ' "$C_GRAY" "$C_RESET"
    read -r reply </dev/tty || break
    [[ "$reply" == [qQ]* ]] && break
    echo
  done
  printf '\n  %sSee you! 👋%s\n\n' "$C_GRAY" "$C_RESET"
}

# ---------------------------------------------------------------------------
# doctor
# ---------------------------------------------------------------------------

fisio::doctor() {
  fisio::ui::header "doctor" "v$FISIO_VERSION"
  local ok=0 warn=0

  _check() { # status label detail
    case "$1" in
      ok) printf '  %s✔%s %-24s %s%s%s\n' "$C_GREEN" "$C_RESET" "$2" "$C_GRAY" "$3" "$C_RESET"; ok=$((ok + 1)) ;;
      opt) printf '  %s○%s %-24s %s%s%s\n' "$C_YELLOW" "$C_RESET" "$2" "$C_GRAY" "$3" "$C_RESET"; warn=$((warn + 1)) ;;
      bad) printf '  %s✘%s %-24s %s%s%s\n' "$C_RED" "$C_RESET" "$2" "$C_GRAY" "$3" "$C_RESET"; warn=$((warn + 1)) ;;
    esac
  }

  fisio::ui::section "REQUIRED"
  _check ok "bash ${BASH_VERSION%%(*}" "≥ 4.0"
  local c
  for c in awk ps df du find ss; do
    if fisio::has "$c"; then _check ok "$c" "$(command -v "$c")"; else _check bad "$c" "not found"; fi
  done
  if [[ -r /proc/stat ]]; then _check ok "/proc" "available"; else _check bad "/proc" "not available (not Linux?)"; fi

  fisio::ui::section "OPTIONAL"
  _opt() { if fisio::has "$1"; then _check ok "$1" "$2"; else _check opt "$1" "$3"; fi; }
  _opt fzf "fuzzy search enabled" "install for a fuzzy picker (apt install fzf)"
  _opt gio "Trash via GIO" "falls back to built-in implementation"
  _opt docker "clean target: docker" "docker target skipped"
  _opt journalctl "clean target: journal" "journal target skipped"
  _opt lsof "extra port details" "not required"
  _opt git "project branch info" "not required"
  _opt systemctl "scheduled tidy" "scheduling unavailable"
  _opt flatpak "installs .flatpak/.flatpakref" "install: sudo apt install flatpak"
  _opt snap "installs .snap" "install: sudo apt install snapd"

  fisio::ui::section "INSTALLATION"
  _check ok "location" "$FISIO_ROOT"
  if [[ -f "$FISIO_CONFIG_FILE" ]]; then
    _check ok "config" "$FISIO_CONFIG_FILE"
  else
    _check opt "config" "none yet — 'fisio config init'"
  fi
  local rc=""
  case "${SHELL##*/}" in zsh) rc=~/.zshrc ;; bash) rc=~/.bashrc ;; esac
  if [[ -n "$rc" ]] && grep -q 'fisio init' "$rc" 2>/dev/null; then
    _check ok "shell integration" "$rc"
  else
    _check opt "shell integration" "add: eval \"\$(fisio init ${SHELL##*/})\""
  fi

  printf '\n  %s%d ok%s · %s%d need attention%s\n\n' "$C_GREEN" "$ok" "$C_RESET" "$C_YELLOW" "$warn" "$C_RESET"
  unset -f _check _opt
}

# ---------------------------------------------------------------------------
# config
# ---------------------------------------------------------------------------

fisio::config_cmd() {
  case "${1:-show}" in
    init)
      if [[ -f "$FISIO_CONFIG_FILE" && "${FISIO_YES:-0}" != 1 ]]; then
        fisio::warn "Config already exists: $FISIO_CONFIG_FILE"
        fisio::confirm "Overwrite with the default template?" || return 0
      fi
      mkdir -p "$(dirname "$FISIO_CONFIG_FILE")"
      fisio::config::template >"$FISIO_CONFIG_FILE"
      fisio::ok "Config created: $FISIO_CONFIG_FILE"
      ;;
    project | edit) shift; fisio::config::project_dirs_cmd "$@" ;;
    path) echo "$FISIO_CONFIG_FILE" ;;
    show)
      fisio::ui::header "config" "$FISIO_CONFIG_FILE"
      local v
      for v in FISIO_WARN_CPU FISIO_WARN_MEM FISIO_WARN_SWAP FISIO_WARN_DISK FISIO_WARN_TEMP \
        FISIO_WARN_BATTERY FISIO_JOURNAL_KEEP FISIO_NODE_MODULES_DAYS FISIO_PROJECT_DEPTH \
        FISIO_EDITOR FISIO_DOWNLOADS_DIR FISIO_TIDY_MIN_AGE_MIN FISIO_TIDY_OLD_DAYS FISIO_APPIMAGE_DIR; do
        printf '  %s%-26s%s %s\n' "$C_TEAL" "$v" "$C_RESET" "${!v:-${C_GRAY}(empty)${C_RESET}}"
      done
      printf '  %s%-26s%s %s\n' "$C_TEAL" "FISIO_PROJECT_DIRS" "$C_RESET" "${FISIO_PROJECT_DIRS[*]/#$HOME/\~}"
      echo
      fisio::hint "Set project folders: fisio config project"
      ;;
    -h | --help)
      cat <<EOF
${C_BOLD}fisio config${C_RESET} — view and change configuration

${C_BOLD}USAGE${C_RESET}
  fisio config                      Show active values
  fisio config project              Interactive: where are your projects?
  fisio config project <DIR>...     Set project folders directly, e.g. fisio config project ~/code
  fisio config init                 Create a config file from the template
  fisio config path                 Print the config file location

  ${C_BOLD}fisio config edit${C_RESET} is the same as ${C_BOLD}fisio config project${C_RESET}.
EOF
      ;;
    *) fisio::die "Unknown config subcommand: $1" ;;
  esac
}

# ---------------------------------------------------------------------------
# init — shell integration
# ---------------------------------------------------------------------------

fisio::init_shell() {
  local sh=${1:-${SHELL##*/}}
  case "$sh" in
    bash | zsh) ;;
    *) fisio::die "Unsupported shell: '$sh' (choose bash or zsh)" ;;
  esac
  cat <<'EOF'
# >>> fisio integration >>>
# fp [query]  — pick a project and cd into it
fp() {
  case " $* " in
    *" -l "*|*" --list "*|*" -o "*|*" --open "*|*" -h "*|*" --help "*)
      command fisio project "$@"; return ;;
  esac
  local _fisio_dir
  _fisio_dir="$(command fisio project --print "$@")" || return
  [ -n "$_fisio_dir" ] && [ -d "$_fisio_dir" ] && cd -- "$_fisio_dir"
}
EOF
  if [[ "$sh" == zsh ]]; then
    printf '_fisio() {\n'
    sed '1d' "$FISIO_ROOT/completions/_fisio" 2>/dev/null | sed 's/^/  /'
    printf '}\n(( $+functions[compdef] )) && compdef _fisio fisio\n'
  else
    cat "$FISIO_ROOT/completions/fisio.bash" 2>/dev/null
  fi
  echo "# <<< fisio integration <<<"
}

# ---------------------------------------------------------------------------
# Dispatcher
# ---------------------------------------------------------------------------

fisio::dispatch() {
  local cmd=$1; shift
  case "$cmd" in
    check | health | h) fisio::cmd::check "$@" ;;
    clean | c) fisio::cmd::clean "$@" ;;
    port | ports | p) fisio::cmd::port "$@" ;;
    project | pr) fisio::cmd::project "$@" ;;
    tidy | r) fisio::cmd::tidy "$@" ;;
    install | i) fisio::cmd::install "$@" ;;
    doctor) fisio::doctor ;;
    config) fisio::config_cmd "$@" ;;
    init) fisio::init_shell "$@" ;;
    menu) fisio::menu ;;
    version) fisio::version ;;
    help) fisio::help ;;
    *)
      fisio::error "Unknown command: '$cmd'"
      fisio::hint "See all commands with: fisio --help"
      return 2 ;;
  esac
}

fisio::main() {
  local -a args=()
  while (( $# )); do
    case "$1" in
      -y | --yes) export FISIO_YES=1 ;;
      --no-color) export FISIO_COLOR=never ;;
      --color) export FISIO_COLOR=always ;;
      *) args+=("$1") ;;
    esac
    shift
  done
  set -- "${args[@]}"

  fisio::init_colors
  fisio::config::load
  fisio::ensure_dirs

  case "${1:-}" in
    "") fisio::menu ;;
    -h | --help) fisio::help ;;
    -V | --version) fisio::version ;;
    *) fisio::dispatch "$@" ;;
  esac
}
