# shellcheck shell=bash
# fisio sehat — pemantau kesehatan sistem.
# shellcheck disable=SC2034

fisio::sehat::help() {
  cat <<EOF
${C_BOLD}fisio sehat${C_RESET} — pemeriksaan kesehatan sistem dalam satu layar

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio sehat [opsi]

${C_BOLD}OPSI${C_RESET}
  -w, --pantau [DETIK]   Perbarui terus-menerus (bawaan: 2 detik)
  -r, --ringkas          Satu baris ringkas (cocok untuk status bar)
  -j, --json             Keluaran JSON untuk skrip lain
  -n, --top N            Jumlah aplikasi terberat yang ditampilkan (bawaan: 5)
  -h, --help             Tampilkan bantuan ini

${C_BOLD}CONTOH${C_RESET}
  fisio sehat
  fisio sehat --pantau 1
  fisio sehat --ringkas        ${C_GRAY}# CPU 12% · RAM 63% · Disk 71% · 54°C · 87%${C_RESET}
  fisio sehat --json | jq .memory
EOF
}

# ---------------------------------------------------------------------------
# Pengumpulan data
# ---------------------------------------------------------------------------

fisio::sehat::_snapshot() {
  cat /proc/uptime /proc/stat /proc/[0-9]*/stat 2>/dev/null
}

# Ambil dua cuplikan /proc, hitung CPU total dan per aplikasi.
# Keluaran: "CPU <persen>" lalu baris "APP\t<nama>\t<byte>\t<cpu%>\t<jumlah>"
fisio::sehat::_sample() {
  local interval=${1:-0.5} hz ncpu page
  hz=$(getconf CLK_TCK 2>/dev/null || echo 100)
  ncpu=$(nproc 2>/dev/null || echo 1)
  page=$(getconf PAGESIZE 2>/dev/null || echo 4096)
  {
    fisio::sehat::_snapshot; echo "@@"; sleep "$interval"; fisio::sehat::_snapshot
    # PSS membagi memori bersama secara adil antar proses (lebih akurat dari RSS)
    grep -H '^Pss:' /proc/[0-9]*/smaps_rollup 2>/dev/null
  } |
    awk -v hz="$hz" -v ncpu="$ncpu" -v page="$page" '
      BEGIN { s = 1; first = 1 }
      /^@@$/ { s = 2; first = 1; next }
      first { up[s] = $1; first = 0; next }
      /^\/proc\/[0-9]+\/smaps_rollup:Pss:/ {
        split($0, q, "/"); pss[q[3]] = $2 * 1024; next
      }
      /^cpu / {
        tot = 0; for (i = 2; i <= 9; i++) tot += $i
        total[s] = tot; idle[s] = $5 + $6; next
      }
      /^[0-9]+ \(/ {
        pid = $1
        p = 0; r = $0
        while ((i = index(substr(r, p + 1), ")")) > 0) p += i
        comm = substr($0, length(pid) + 3, p - length(pid) - 3)
        n = split(substr($0, p + 2), f, " ")
        ticks = f[12] + f[13]
        if (s == 1) { t1[pid] = ticks; next }
        d = (pid in t1) ? ticks - t1[pid] : 0
        if (d < 0) d = 0
        pc[pid] = comm; prss[pid] = f[22] * page; pd[pid] = d
      }
      END {
        for (pid in pc) {
          c = pc[pid]
          mem[c] += (pid in pss) ? pss[pid] : prss[pid]
          cpu[c] += pd[pid]; cnt[c]++
        }
        dt = total[2] - total[1]; di = idle[2] - idle[1]
        pct = (dt > 0) ? int((dt - di) * 100 / dt + 0.5) : 0
        print "CPU " pct
        el = up[2] - up[1]; if (el <= 0) el = 0.5
        for (c in mem) {
          if (mem[c] == 0 && cpu[c] == 0) continue
          cp = cpu[c] / hz / el / ncpu * 100
          printf "APP\t%s\t%d\t%.1f\t%d\n", c, mem[c], cp, cnt[c]
        }
      }'
}

fisio::sehat::_temp() {
  local h name t best=""
  for h in /sys/class/hwmon/hwmon*; do
    [[ -r "$h/name" ]] || continue
    name=$(<"$h/name")
    case "$name" in
      coretemp | k10temp | zenpower | cpu_thermal | soc_thermal)
        [[ -r "$h/temp1_input" ]] && { best=$(<"$h/temp1_input"); break; } ;;
    esac
  done
  if [[ -z "$best" ]]; then
    for t in /sys/class/thermal/thermal_zone*/temp; do
      [[ -r "$t" ]] || continue
      t=$(<"$t")
      [[ "$t" =~ ^[0-9]+$ ]] || continue
      (( ${best:-0} < t )) && best=$t
    done
  fi
  [[ -n "$best" ]] && echo $(( best / 1000 ))
}

fisio::sehat::_battery() {
  local b
  for b in /sys/class/power_supply/BAT*; do
    [[ -r "$b/capacity" ]] || continue
    S_BAT_PCT=$(<"$b/capacity")
    case "$(cat "$b/status" 2>/dev/null)" in
      Charging) S_BAT_STATUS="mengisi" ;;
      Discharging) S_BAT_STATUS="memakai baterai" ;;
      Full) S_BAT_STATUS="penuh" ;;
      "Not charging") S_BAT_STATUS="tidak mengisi" ;;
      *) S_BAT_STATUS="" ;;
    esac
    return
  done
}

fisio::sehat::_zram() {
  local d orig=0 used=0 a b c
  for d in /sys/block/zram*; do
    [[ -r "$d/mm_stat" ]] || continue
    read -r a b c _ <"$d/mm_stat"
    orig=$((orig + a)) used=$((used + c))
  done
  S_ZRAM_ORIG=$orig S_ZRAM_USED=$used S_ZRAM_RATIO=""
  (( used > 0 )) && S_ZRAM_RATIO=$(awk -v o="$orig" -v u="$used" 'BEGIN{printf "%.1f", o/u}')
}

fisio::sehat::_oom_guard() {
  local p
  for p in earlyoom nohang systemd-oomd; do
    if pgrep -x "$p" >/dev/null 2>&1; then S_OOM_GUARD=$p; return; fi
  done
  S_OOM_GUARD=""
}

fisio::sehat::_disks() {
  S_DISKS=()
  local line
  while IFS= read -r line; do S_DISKS+=("$line"); done < <(
    df -P -B1 -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs \
      -x fuse.snapfuse -x fuse.portal -x nsfs -x ramfs 2>/dev/null |
      awk 'NR > 1 {
        mnt = $6; for (i = 7; i <= NF; i++) mnt = mnt " " $i
        if (mnt ~ /^\/(boot|snap|var\/snap|run|sys|proc|dev)(\/|$)/) next
        if ($1 in seen) next; seen[$1] = 1
        used = $3; total = $3 + $4
        if (total <= 0) next
        printf "%s\t%d\t%d\t%d\n", mnt, used, $2, int(used * 100 / total + 0.5)
      }'
  )
}

fisio::sehat::collect() {
  local top=${1:-5} key v line
  S_HOST=$(fisio::hostname)
  S_KERNEL=$(uname -sr)
  S_UPTIME=$(awk '{print int($1)}' /proc/uptime)
  S_CPU_CORES=$(nproc 2>/dev/null || echo 1)
  S_CPU_MODEL=$(awk -F': *' '/^model name/{print $2; exit}' /proc/cpuinfo 2>/dev/null)
  read -r S_LOAD1 S_LOAD5 S_LOAD15 _ </proc/loadavg

  local mem_total=0 mem_avail=0 swap_total=0 swap_free=0
  while read -r key v _; do
    case "$key" in
      MemTotal:) mem_total=$((v * 1024)) ;;
      MemAvailable:) mem_avail=$((v * 1024)) ;;
      SwapTotal:) swap_total=$((v * 1024)) ;;
      SwapFree:) swap_free=$((v * 1024)) ;;
    esac
  done </proc/meminfo
  S_MEM_TOTAL=$mem_total
  S_MEM_USED=$((mem_total - mem_avail))
  S_MEM_PCT=$(fisio::percent "$S_MEM_USED" "$S_MEM_TOTAL")
  S_SWAP_TOTAL=$swap_total
  S_SWAP_USED=$((swap_total - swap_free))
  S_SWAP_PCT=$(fisio::percent "$S_SWAP_USED" "$S_SWAP_TOTAL")

  fisio::sehat::_zram
  S_TEMP=$(fisio::sehat::_temp)
  S_BAT_PCT="" S_BAT_STATUS=""
  fisio::sehat::_battery
  fisio::sehat::_oom_guard
  fisio::sehat::_disks

  S_APPS=() S_CPU_PCT=0 S_TOP_CPU_APP="" S_TOP_CPU_PCT=0
  local sample apps
  sample=$(fisio::sehat::_sample "${FISIO_SAMPLE_INTERVAL:-0.5}")
  S_CPU_PCT=$(awk '/^CPU /{print $2}' <<<"$sample")
  apps=$(grep '^APP' <<<"$sample")
  while IFS=$'\t' read -r _ name mem cpu cnt; do
    [[ -n "$name" ]] && S_APPS+=("$name"$'\t'"$mem"$'\t'"$cpu"$'\t'"$cnt")
  done < <(sort -t$'\t' -k3,3nr <<<"$apps" | head -n "$top")
  line=$(sort -t$'\t' -k4,4gr <<<"$apps" | head -n1)
  if [[ -n "$line" ]]; then
    S_TOP_CPU_APP=$(cut -f2 <<<"$line")
    S_TOP_CPU_PCT=$(cut -f4 <<<"$line")
  fi
}

# ---------------------------------------------------------------------------
# Saran
# ---------------------------------------------------------------------------

fisio::sehat::advice() {
  S_ADVICE=()
  local top_name="" top_mem=0 d mnt pct
  if (( ${#S_APPS[@]} > 0 )); then
    IFS=$'\t' read -r top_name top_mem _ _ <<<"${S_APPS[0]}"
  fi

  if (( S_CPU_PCT >= FISIO_WARN_CPU )); then
    S_ADVICE+=("warn|CPU sibuk ${S_CPU_PCT}% — ${S_TOP_CPU_APP:-?} memakai ${S_TOP_CPU_PCT}%.")
  fi
  if (( S_MEM_PCT >= FISIO_WARN_MEM )); then
    S_ADVICE+=("warn|RAM ${S_MEM_PCT}% terpakai — ${top_name} memakai $(fisio::human_bytes "$top_mem"). Tutup yang tidak dipakai.")
  fi
  if (( S_SWAP_TOTAL > 0 && S_SWAP_PCT >= FISIO_WARN_SWAP )); then
    S_ADVICE+=("warn|Swap ${S_SWAP_PCT}% terpakai — sistem mulai kekurangan RAM.")
  fi
  for d in "${S_DISKS[@]}"; do
    IFS=$'\t' read -r mnt _ _ pct <<<"$d"
    if (( pct >= FISIO_WARN_DISK )); then
      S_ADVICE+=("warn|Disk ${mnt} ${pct}% penuh — jalankan 'fisio bersih' untuk mengosongkan ruang.")
    fi
  done
  if [[ -n "$S_TEMP" ]] && (( S_TEMP >= FISIO_WARN_TEMP )); then
    S_ADVICE+=("warn|Suhu CPU ${S_TEMP}°C — periksa kipas dan ventilasi.")
  fi
  if [[ -n "$S_BAT_PCT" && "$S_BAT_STATUS" == "memakai baterai" ]] && (( S_BAT_PCT <= FISIO_WARN_BATTERY )); then
    S_ADVICE+=("warn|Baterai tinggal ${S_BAT_PCT}% — colokkan charger.")
  fi
  if [[ -z "$S_OOM_GUARD" ]]; then
    S_ADVICE+=("info|Belum ada pelindung OOM. Pasang 'earlyoom' agar sistem tidak membeku saat RAM habis.")
  fi
  if (( S_SWAP_TOTAL == 0 )); then
    S_ADVICE+=("info|Tidak ada swap. Pertimbangkan zram (swap terkompresi di RAM).")
  fi
}

# ---------------------------------------------------------------------------
# Tampilan
# ---------------------------------------------------------------------------

fisio::sehat::_row() {
  # label persen warna detail
  local label=$1 pct=$2 color=$3 detail=$4 pctstr=${5:-"$2%"}
  printf '  %s%-9s%s %s %s%5s%s   %s%s%s\n' \
    "$C_BOLD" "$label" "$C_RESET" "$(fisio::ui::bar "$pct" 24 "$color")" \
    "$color$C_BOLD" "$pctstr" "$C_RESET" "$C_GRAY" "$detail" "$C_RESET"
}

fisio::sehat::render() {
  local c detail
  fisio::ui::header "sehat" "$S_HOST" "$S_KERNEL" "aktif $(fisio::duration "$S_UPTIME")"

  c=$(fisio::level_color "$S_CPU_PCT" 60 "$FISIO_WARN_CPU")
  fisio::sehat::_row "CPU" "$S_CPU_PCT" "$c" "${S_CPU_CORES} inti · beban ${S_LOAD1} ${S_LOAD5} ${S_LOAD15}"

  c=$(fisio::level_color "$S_MEM_PCT" 70 "$FISIO_WARN_MEM")
  fisio::sehat::_row "RAM" "$S_MEM_PCT" "$c" \
    "$(fisio::human_bytes "$S_MEM_USED") / $(fisio::human_bytes "$S_MEM_TOTAL")"

  if (( S_SWAP_TOTAL > 0 )); then
    c=$(fisio::level_color "$S_SWAP_PCT" 40 "$FISIO_WARN_SWAP")
    detail="$(fisio::human_bytes "$S_SWAP_USED") / $(fisio::human_bytes "$S_SWAP_TOTAL")"
    [[ -n "$S_ZRAM_RATIO" ]] && detail+=" · zram ${S_ZRAM_RATIO}× kompresi"
    fisio::sehat::_row "Swap" "$S_SWAP_PCT" "$c" "$detail"
  fi

  if [[ -n "$S_TEMP" ]]; then
    c=$(fisio::level_color "$S_TEMP" 65 "$FISIO_WARN_TEMP")
    fisio::sehat::_row "Suhu" "$S_TEMP" "$c" "CPU" "${S_TEMP}°C"
  fi

  if [[ -n "$S_BAT_PCT" ]]; then
    local inv=$((100 - S_BAT_PCT))
    c=$(fisio::level_color "$inv" 70 $((100 - FISIO_WARN_BATTERY)))
    fisio::sehat::_row "Baterai" "$S_BAT_PCT" "$c" "$S_BAT_STATUS"
  fi

  if (( ${#S_DISKS[@]} > 0 )); then
    fisio::ui::section "PENYIMPANAN"
    local d mnt used total pct label
    for d in "${S_DISKS[@]}"; do
      IFS=$'\t' read -r mnt used total pct <<<"$d"
      label=$mnt
      (( ${#label} > 9 )) && label=${mnt##*/}
      (( ${#label} > 9 )) && label="${label:0:8}…"
      c=$(fisio::level_color "$pct" 75 "$FISIO_WARN_DISK")
      fisio::sehat::_row "$label" "$pct" "$c" \
        "$(fisio::human_bytes "$used") / $(fisio::human_bytes "$total")"
    done
  fi

  if (( ${#S_APPS[@]} > 0 )); then
    fisio::ui::section "APLIKASI TERBERAT"
    printf '  %s%-3s %-22s %10s %8s %8s%s\n' "$C_GRAY" "#" "Aplikasi" "Memori" "CPU" "Proses" "$C_RESET"
    local i=1 a name mem cpu cnt mc
    for a in "${S_APPS[@]}"; do
      IFS=$'\t' read -r name mem cpu cnt <<<"$a"
      (( ${#name} > 22 )) && name="${name:0:21}…"
      mc=$C_WHITE
      (( mem > S_MEM_TOTAL / 5 )) && mc=$C_YELLOW
      printf '  %s%-3s%s %-22s %s%10s%s %7s%% %8s\n' "$C_TEAL" "$i" "$C_RESET" "$name" \
        "$mc" "$(fisio::human_bytes "$mem")" "$C_RESET" "$cpu" "$cnt"
      i=$((i + 1))
    done
  fi

  fisio::ui::section "SARAN"
  if (( ${#S_ADVICE[@]} == 0 )); then
    printf '  %s✔%s Semua sehat. Sistem dalam kondisi prima.\n' "$C_GREEN" "$C_RESET"
  else
    local a lvl msg
    for a in "${S_ADVICE[@]}"; do
      lvl=${a%%|*} msg=${a#*|}
      if [[ "$lvl" == warn ]]; then
        printf '  %s▲%s %s\n' "$C_YELLOW" "$C_RESET" "$msg"
      else
        printf '  %s●%s %s%s%s\n' "$C_BLUE" "$C_RESET" "$C_GRAY" "$msg" "$C_RESET"
      fi
    done
  fi
  if [[ -n "$S_OOM_GUARD" ]]; then
    printf '  %s✔%s Pelindung OOM aktif: %s\n' "$C_GREEN" "$C_RESET" "$S_OOM_GUARD"
  fi
  echo
}

fisio::sehat::render_brief() {
  local out d mnt pct root_pct=""
  for d in "${S_DISKS[@]}"; do
    IFS=$'\t' read -r mnt _ _ pct <<<"$d"
    [[ "$mnt" == / ]] && root_pct=$pct
  done
  out="CPU ${S_CPU_PCT}% · RAM ${S_MEM_PCT}%"
  (( S_SWAP_TOTAL > 0 )) && out+=" · Swap ${S_SWAP_PCT}%"
  [[ -n "$root_pct" ]] && out+=" · Disk ${root_pct}%"
  [[ -n "$S_TEMP" ]] && out+=" · ${S_TEMP}°C"
  [[ -n "$S_BAT_PCT" ]] && out+=" · Bat ${S_BAT_PCT}%"
  printf '%s\n' "$out"
}

fisio::sehat::_json_str() {
  local s=$1
  s=${s//\\/\\\\} s=${s//\"/\\\"}
  printf '"%s"' "$s"
}

fisio::sehat::render_json() {
  local d mnt used total pct a name mem cpu cnt sep lvl msg
  printf '{\n'
  printf '  "host": %s,\n' "$(fisio::sehat::_json_str "$S_HOST")"
  printf '  "kernel": %s,\n' "$(fisio::sehat::_json_str "$S_KERNEL")"
  printf '  "uptime_seconds": %d,\n' "$S_UPTIME"
  printf '  "cpu": {"percent": %d, "cores": %d, "model": %s, "load": [%s, %s, %s]},\n' \
    "$S_CPU_PCT" "$S_CPU_CORES" "$(fisio::sehat::_json_str "$S_CPU_MODEL")" "$S_LOAD1" "$S_LOAD5" "$S_LOAD15"
  printf '  "memory": {"total": %d, "used": %d, "percent": %d},\n' "$S_MEM_TOTAL" "$S_MEM_USED" "$S_MEM_PCT"
  printf '  "swap": {"total": %d, "used": %d, "percent": %d, "zram_ratio": %s},\n' \
    "$S_SWAP_TOTAL" "$S_SWAP_USED" "$S_SWAP_PCT" "${S_ZRAM_RATIO:-null}"
  printf '  "temperature_c": %s,\n' "${S_TEMP:-null}"
  if [[ -n "$S_BAT_PCT" ]]; then
    printf '  "battery": {"percent": %d, "status": %s},\n' "$S_BAT_PCT" "$(fisio::sehat::_json_str "$S_BAT_STATUS")"
  else
    printf '  "battery": null,\n'
  fi
  printf '  "oom_guard": %s,\n' "$( [[ -n "$S_OOM_GUARD" ]] && fisio::sehat::_json_str "$S_OOM_GUARD" || echo null)"
  printf '  "disks": ['
  sep=""
  for d in "${S_DISKS[@]}"; do
    IFS=$'\t' read -r mnt used total pct <<<"$d"
    printf '%s\n    {"mount": %s, "used": %d, "total": %d, "percent": %d}' "$sep" "$(fisio::sehat::_json_str "$mnt")" "$used" "$total" "$pct"
    sep=","
  done
  printf '\n  ],\n  "top_apps": ['
  sep=""
  for a in "${S_APPS[@]}"; do
    IFS=$'\t' read -r name mem cpu cnt <<<"$a"
    printf '%s\n    {"name": %s, "memory": %d, "cpu_percent": %s, "processes": %d}' "$sep" "$(fisio::sehat::_json_str "$name")" "$mem" "$cpu" "$cnt"
    sep=","
  done
  printf '\n  ],\n  "advice": ['
  sep=""
  for a in "${S_ADVICE[@]}"; do
    lvl=${a%%|*} msg=${a#*|}
    printf '%s\n    {"level": %s, "message": %s}' "$sep" "$(fisio::sehat::_json_str "$lvl")" "$(fisio::sehat::_json_str "$msg")"
    sep=","
  done
  printf '\n  ]\n}\n'
}

# ---------------------------------------------------------------------------
# Titik masuk
# ---------------------------------------------------------------------------

fisio::cmd::sehat() {
  local mode=normal interval=2 top=5
  while (( $# )); do
    case "$1" in
      -w | --pantau | --watch)
        mode=watch
        if [[ "${2:-}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then interval=$2; shift; fi ;;
      -r | --ringkas | --brief) mode=brief ;;
      -j | --json) mode=json ;;
      -n | --top) top=${2:?butuh angka}; shift ;;
      -h | --help) fisio::sehat::help; return ;;
      *) fisio::die "Opsi tidak dikenal: $1 (lihat 'fisio sehat --help')" ;;
    esac
    shift
  done

  case "$mode" in
    brief) FISIO_SAMPLE_INTERVAL=0.3 fisio::sehat::collect "$top"; fisio::sehat::render_brief ;;
    json) fisio::sehat::collect "$top"; fisio::sehat::advice; fisio::sehat::render_json ;;
    watch)
      trap 'printf "\e[?25h\n"; exit 0' INT TERM
      printf '\e[?25l'
      while :; do
        fisio::sehat::collect "$top"
        fisio::sehat::advice
        local frame
        frame=$(fisio::sehat::render)
        printf '\e[H\e[2J%s\n  %sDiperbarui tiap %ss · Ctrl+C untuk keluar%s\n' \
          "$frame" "$C_GRAY" "$interval" "$C_RESET"
        sleep "$interval"
      done ;;
    *) fisio::sehat::collect "$top"; fisio::sehat::advice; fisio::sehat::render ;;
  esac
}
