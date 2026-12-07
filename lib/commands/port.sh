# shellcheck shell=bash
# fisio port — who is using a port, and stop it if needed.

fisio::port::help() {
  cat <<EOF
${C_BOLD}fisio port${C_RESET} — see which ports are in use and stop their processes

${C_BOLD}USAGE${C_RESET}
  fisio port                   List all listening TCP ports
  fisio port <PORT>...         Show the process on a port and offer to stop it
  fisio port <NAME>            Filter the list by process/command name (e.g. node)
  fisio port --free [START]    Find the first free port from START (default 3000)

${C_BOLD}OPTIONS${C_RESET}
  -k, --kill              Stop the process on the port (still asks to confirm)
  -f, --force             Use SIGKILL if the process won't stop
  -u, --udp               Include UDP ports in the list
  -b, --free              Find a free port
  -h, --help              Show this help

${C_BOLD}EXAMPLES${C_RESET}
  fisio port
  fisio port 3000
  fisio port node              ${C_GRAY}# ports used by node processes${C_RESET}
  fisio port 3000 5173 --kill -y
  npm run dev -- --port \$(fisio port --free 5173)
EOF
}

# Output per line: proto<TAB>port<TAB>address<TAB>pid<TAB>name
fisio::port::_listening() {
  ss -H -lntup 2>/dev/null | awk -v udp="${1:-0}" '
    {
      proto = $1; loc = $5; proc = (NF >= 7) ? $7 : ""
      if (proto == "udp" && udp != 1) next
      n = split(loc, a, ":"); port = a[n]
      addr = substr(loc, 1, length(loc) - length(port) - 1)
      sub(/%.*/, "", addr)
      name = ""; pid = ""
      if (match(proc, /\("[^"]+"/)) name = substr(proc, RSTART + 2, RLENGTH - 3)
      if (match(proc, /pid=[0-9]+/)) pid = substr(proc, RSTART + 4, RLENGTH - 4)
      key = proto ":" port ":" pid
      if (key in seen) { if (index(addrs[key], addr) == 0) addrs[key] = addrs[key] "," addr; next }
      seen[key] = 1; order[++k] = key; addrs[key] = addr
      row[key] = proto "\t" port "\t%ADDR%\t" pid "\t" name
    }
    END {
      for (i = 1; i <= k; i++) { r = row[order[i]]; sub(/%ADDR%/, addrs[order[i]], r); print r }
    }' | sort -t$'\t' -k2,2n -k1,1
}

# Access scope: all / local / a specific address
fisio::port::_scope() {
  local addrs=$1 a scope=""
  IFS=, read -r -a list <<<"$addrs"
  for a in "${list[@]}"; do
    case "$a" in
      0.0.0.0 | "[::]" | "*" | "") echo "all"; return ;;
      127.* | "[::1]" | "[::ffff:127."*) scope=${scope:-local} ;;
      *) scope=$a ;;
    esac
  done
  echo "${scope:-local}"
}

fisio::port::_cmdline() {
  local pid=$1 c
  [[ -r "/proc/$pid/cmdline" ]] || return 0
  c=$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null)
  c=${c% }
  printf '%s' "${c/#$HOME/\~}"
}

fisio::port::_pids_for() {
  local port=$1
  fisio::port::_listening 1 | awk -F'\t' -v p="$port" '$2 == p && $4 != "" {print $4}' | sort -u
}

fisio::port::_in_use() {
  local port=$1
  [[ -n "$(ss -H -ltnu "sport = :$port" 2>/dev/null)" ]]
}

fisio::port::list() {
  local udp=$1 filter=${2:-} line proto port addrs pid name scope sc cmd count=0
  local -a rows=() all=()
  mapfile -t all < <(fisio::port::_listening "$udp")
  if [[ -n "$filter" ]]; then
    for line in "${all[@]}"; do
      IFS=$'\t' read -r _ _ _ pid name <<<"$line"
      cmd=""
      [[ -n "$pid" ]] && cmd=$(fisio::port::_cmdline "$pid")
      [[ "${name,,} ${cmd,,}" == *"${filter,,}"* ]] && rows+=("$line")
    done
  else
    rows=("${all[@]}")
  fi
  count=${#rows[@]}
  if [[ -n "$filter" ]]; then
    fisio::ui::header "port" "$count port(s) matching '$filter'"
  else
    fisio::ui::header "port" "$count port(s) listening"
  fi
  if (( count == 0 )); then
    fisio::ok "No listening ports."
    echo
    return
  fi
  printf '  %s%-7s %-5s %-8s %-8s %-16s %s%s\n' "$C_GRAY" "PORT" "PROTO" "ACCESS" "PID" "PROCESS" "COMMAND" "$C_RESET"
  local hidden=0 width
  width=$(fisio::term_width)
  for line in "${rows[@]}"; do
    IFS=$'\t' read -r proto port addrs pid name <<<"$line"
    scope=$(fisio::port::_scope "$addrs")
    case "$scope" in
      all) sc=$C_YELLOW ;;
      local) sc=$C_GREEN ;;
      *) sc=$C_BLUE ;;
    esac
    cmd=""
    if [[ -n "$pid" ]]; then
      cmd=$(fisio::port::_cmdline "$pid")
      local exe=${cmd%% *} rest=""
      [[ "$cmd" == *" "* ]] && rest=" ${cmd#* }"
      cmd="${exe##*/}$rest"
    fi
    [[ -z "$pid" ]] && hidden=$((hidden + 1))
    local maxc=$(( width - 52 ))
    (( maxc < 10 )) && maxc=10
    (( ${#cmd} > maxc )) && cmd="${cmd:0:$((maxc - 1))}…"
    (( ${#name} > 16 )) && name="${name:0:15}…"
    printf '  %s%-7s%s %-5s %s%-8s%s %-8s %-16s %s%s%s\n' "$C_TEAL$C_BOLD" "$port" "$C_RESET" "$proto" \
      "$sc" "$scope" "$C_RESET" "${pid:--}" "${name:--}" "$C_GRAY" "$cmd" "$C_RESET"
  done
  echo
  printf '  %s●%s %sall%s = open to the network   %s●%s %slocal%s = this computer only\n' \
    "$C_YELLOW" "$C_RESET" "$C_GRAY" "$C_RESET" "$C_GREEN" "$C_RESET" "$C_GRAY" "$C_RESET"
  if (( hidden > 0 && EUID != 0 )); then
    fisio::hint "$hidden process(es) owned by other users/system are hidden. See all: sudo fisio port"
  fi
  fisio::hint "Details & stop: fisio port <PORT>"
  echo
}

fisio::port::_wait_exit() {
  local pid=$1 tries=${2:-25}
  while (( tries-- > 0 )); do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.2
  done
  return 1
}

fisio::port::kill_pid() {
  local pid=$1 force=$2
  if (( force )); then
    kill -KILL "$pid" 2>/dev/null || { fisio::error "Could not kill PID $pid (permission denied?)"; return 1; }
    fisio::port::_wait_exit "$pid" 10
    fisio::ok "Process $pid force-killed (SIGKILL)."
    return 0
  fi
  kill -TERM "$pid" 2>/dev/null || { fisio::error "Could not signal PID $pid (permission denied?)"; return 1; }
  if fisio::ui::spin "Waiting for process $pid to exit…" fisio::port::_wait_exit "$pid" 25; then
    fisio::ok "Process $pid exited cleanly (SIGTERM)."
    return 0
  fi
  fisio::warn "Process $pid did not respond to SIGTERM."
  if fisio::confirm "Force kill with SIGKILL?" y; then
    fisio::port::kill_pid "$pid" 1
  else
    return 1
  fi
}

fisio::port::detail() {
  local port=$1 kill=$2 force=$3
  if ! [[ "$port" =~ ^[0-9]+$ ]] || (( port < 1 || port > 65535 )); then
    fisio::error "Invalid port: '$port' (1–65535)"
    return 2
  fi

  local -a pids=()
  mapfile -t pids < <(fisio::port::_pids_for "$port")

  if (( ${#pids[@]} == 0 )); then
    if fisio::port::_in_use "$port"; then
      printf '  %s●%s Port %s%s%s is in use, but the process belongs to another user or the system.\n' \
        "$C_YELLOW" "$C_RESET" "$C_BOLD" "$port" "$C_RESET"
      fisio::hint "Run with sudo to see & stop it: sudo fisio port $port"
      echo
      return 1
    fi
    printf '  %s✔%s Port %s%s%s is free — ready to use.\n\n' "$C_GREEN" "$C_RESET" "$C_BOLD" "$port" "$C_RESET"
    return 0
  fi

  local pid name user etime rss cwd cmd scope addrs
  for pid in "${pids[@]}"; do
    name=$(cat "/proc/$pid/comm" 2>/dev/null || echo "?")
    user=$(ps -o user= -p "$pid" 2>/dev/null | tr -d ' ')
    etime=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
    rss=$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ')
    cwd=$(readlink "/proc/$pid/cwd" 2>/dev/null)
    cmd=$(fisio::port::_cmdline "$pid")
    addrs=$(fisio::port::_listening 1 | awk -F'\t' -v p="$port" -v id="$pid" '$2 == p && $4 == id {print $3; exit}')
    scope=$(fisio::port::_scope "$addrs")

    printf '  %s●%s Port %s%s%s is used by %s%s%s %s(PID %s)%s\n\n' "$C_RED" "$C_RESET" \
      "$C_BOLD$C_TEAL" "$port" "$C_RESET" "$C_BOLD" "$name" "$C_RESET" "$C_GRAY" "$pid" "$C_RESET"
    printf '    %s%-10s%s %s\n' "$C_GRAY" "Command" "$C_RESET" "${cmd:-—}"
    printf '    %s%-10s%s %s\n' "$C_GRAY" "Folder" "$C_RESET" "${cwd:+${cwd/#$HOME/\~}}"
    printf '    %s%-10s%s %s\n' "$C_GRAY" "User" "$C_RESET" "${user:-—}"
    [[ -n "$etime" ]] && printf '    %s%-10s%s %s\n' "$C_GRAY" "Running" "$C_RESET" "$(fisio::duration "$etime")"
    [[ -n "$rss" ]] && printf '    %s%-10s%s %s\n' "$C_GRAY" "Memory" "$C_RESET" "$(fisio::human_bytes $((rss * 1024)))"
    printf '    %s%-10s%s %s %s(%s)%s\n\n' "$C_GRAY" "Access" "$C_RESET" "$scope" "$C_GRAY" "${addrs//,/, }" "$C_RESET"

    if (( kill )) || { fisio::is_tty && [[ "${FISIO_YES:-0}" != 1 ]]; }; then
      if fisio::confirm "Stop $name (PID $pid)?"; then
        fisio::port::kill_pid "$pid" "$force"
      else
        fisio::hint "Left running."
      fi
      echo
    fi
  done
}

fisio::port::free() {
  local p=${1:-3000}
  [[ "$p" =~ ^[0-9]+$ ]] || fisio::die "Invalid start port: $p"
  local used
  used=$(ss -H -ltnu 2>/dev/null | awk '{n = split($5, a, ":"); print a[n]}' | sort -un)
  while (( p <= 65535 )); do
    grep -qx "$p" <<<"$used" || { echo "$p"; return 0; }
    p=$((p + 1))
  done
  fisio::die "No free port found."
}

fisio::cmd::port() {
  local kill=0 force=0 udp=0 free=0 free_from=""
  local -a ports=() filters=()
  fisio::has ss || fisio::die "The 'ss' command (iproute2) is required."
  while (( $# )); do
    case "$1" in
      -k | --kill) kill=1 ;;
      -f | --force) force=1 kill=1 ;;
      -u | --udp) udp=1 ;;
      -b | --free)
        free=1
        if [[ "${2:-}" =~ ^[0-9]+$ ]]; then free_from=$2; shift; fi ;;
      -h | --help) fisio::port::help; return ;;
      -*) fisio::die "Unknown option: $1 (see 'fisio port --help')" ;;
      *)
        if [[ "$1" =~ ^[0-9]+$ ]]; then ports+=("$1")
        elif [[ "$1" =~ ^[0-9] ]]; then fisio::die "Invalid port: '$1'"
        else filters+=("$1"); fi ;;
    esac
    shift
  done

  if (( free )); then fisio::port::free "$free_from"; return; fi
  if (( ${#ports[@]} == 0 )); then
    (( kill )) && fisio::die "Give a port to stop, e.g. fisio port 3000 --kill"
    fisio::port::list "$udp" "${filters[*]}"
    return
  fi
  fisio::ui::header "port" "${ports[*]}"
  local p rc=0
  for p in "${ports[@]}"; do fisio::port::detail "$p" "$kill" "$force" || rc=$?; done
  return "$rc"
}
