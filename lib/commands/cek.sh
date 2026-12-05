# shellcheck shell=bash
# fisio cek — pemantau kesehatan sistem, daftar proses, dan penghenti proses.
# shellcheck disable=SC2034

fisio::cek::help() {
  cat <<EOF
${C_BOLD}fisio cek${C_RESET} — pemeriksaan kesehatan sistem dan proses dalam satu layar

${C_BOLD}PENGGUNAAN${C_RESET}
  fisio cek [opsi]
  fisio cek --proses [NAMA]          Semua proses (atau yang cocok dengan NAMA)
  fisio cek --matikan <PID|NAMA>...  Hentikan proses (tetap minta konfirmasi)

${C_BOLD}OPSI${C_RESET}
  -w, --pantau [DETIK]   Perbarui terus-menerus (bawaan: 2 detik)
  -r, --ringkas          Satu baris ringkas (cocok untuk status bar)
  -j, --json             Keluaran JSON untuk skrip lain
  -n, --top N            Jumlah aplikasi terberat yang ditampilkan (bawaan: 5)
  -p, --proses           Tampilkan semua proses: PID, pengguna, memori, CPU, perintah
  -k, --matikan, --kill  Hentikan proses berdasarkan PID atau nama persis
  -f, --paksa, --force   Pakai SIGKILL langsung
  -h, --help             Tampilkan bantuan ini

  Di terminal, ${C_BOLD}fisio cek${C_RESET} menawarkan: pilih aplikasi dengan ↑/↓ untuk melihat
  semua prosesnya, lalu ketik PID (atau ${C_BOLD}semua${C_RESET}) untuk menghentikannya.

${C_BOLD}CONTOH${C_RESET}
  fisio cek
  fisio cek --pantau 1
  fisio cek --ringkas          ${C_GRAY}# CPU 12% · RAM 63% · Disk 71% · 54°C · 87%${C_RESET}
  fisio cek --json | jq .memory
  fisio cek --proses brave
  fisio cek --matikan brave    ${C_GRAY}# semua proses bernama brave${C_RESET}
  fisio cek --matikan 4123 4188 -y
EOF
}

# ---------------------------------------------------------------------------
# Pengumpulan data
# ---------------------------------------------------------------------------

fisio::cek::_snapshot() {
  cat /proc/uptime /proc/stat /proc/[0-9]*/stat 2>/dev/null
}

# Ambil dua cuplikan /proc, hitung CPU total dan per aplikasi.
# Keluaran: "CPU <persen>", baris "APP\t<nama>\t<byte>\t<cpu%>\t<jumlah>",
# dan baris "PROC\t<pid>\t<nama>\t<byte>\t<cpu%>" per proses.
fisio::cek::_sample() {
  local interval=${1:-0.5} hz ncpu page
  hz=$(getconf CLK_TCK 2>/dev/null || echo 100)
  ncpu=$(nproc 2>/dev/null || echo 1)
  page=$(getconf PAGESIZE 2>/dev/null || echo 4096)
  {
    fisio::cek::_snapshot; echo "@@"; sleep "$interval"; fisio::cek::_snapshot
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
        el = up[2] - up[1]; if (el <= 0) el = 0.5
        for (pid in pc) {
          c = pc[pid]
          m = (pid in pss) ? pss[pid] : prss[pid]
          mem[c] += m; cpu[c] += pd[pid]; cnt[c]++
          if (m > 0) printf "PROC\t%s\t%s\t%d\t%.1f\n", pid, c, m, pd[pid] / hz / el / ncpu * 100
        }
        dt = total[2] - total[1]; di = idle[2] - idle[1]
        pct = (dt > 0) ? int((dt - di) * 100 / dt + 0.5) : 0
        print "CPU " pct
        for (c in mem) {
          if (mem[c] == 0 && cpu[c] == 0) continue
          cp = cpu[c] / hz / el / ncpu * 100
          printf "APP\t%s\t%d\t%.1f\t%d\n", c, mem[c], cp, cnt[c]
        }
      }'
}

fisio::cek::_temp() {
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

fisio::cek::_battery() {
  local b p ac=0 ps=${FISIO_POWER_SUPPLY:-/sys/class/power_supply}
  # Charger: adaptor (Mains) atau USB-C PD yang online.
  for p in "$ps"/*; do
    case "$(cat "$p/type" 2>/dev/null)" in Mains | USB*) ;; *) continue ;; esac
    [[ "$(cat "$p/online" 2>/dev/null)" == 1 ]] && { ac=1; break; }
  done
  for b in "$ps"/BAT*; do
    [[ -r "$b/capacity" ]] || continue
    S_BAT_PCT=$(<"$b/capacity")
    case "$(cat "$b/status" 2>/dev/null)" in
      Charging) S_BAT_STATUS="mengisi" ;;
      Discharging) S_BAT_STATUS="memakai baterai" ;;
      Full) S_BAT_STATUS="penuh" ;;
      # Charger terpasang tapi firmware menahan pengisian (hampir penuh / batas pengisian).
      "Not charging")
        if (( ! ac )); then S_BAT_STATUS="tidak mengisi"
        elif (( S_BAT_PCT >= 95 )); then S_BAT_STATUS="penuh"
        else S_BAT_STATUS="pengisian ditahan"; fi ;;
      *) S_BAT_STATUS="" ;;
    esac
    (( ac )) && [[ "$S_BAT_STATUS" != "memakai baterai" ]] && S_BAT_STATUS="charger terpasang${S_BAT_STATUS:+ · $S_BAT_STATUS}"
    return
  done
}

fisio::cek::_zram() {
  local d orig=0 used=0 a b c
  for d in /sys/block/zram*; do
    [[ -r "$d/mm_stat" ]] || continue
    read -r a b c _ <"$d/mm_stat"
    orig=$((orig + a)) used=$((used + c))
  done
  S_ZRAM_ORIG=$orig S_ZRAM_USED=$used S_ZRAM_RATIO=""
  (( used > 0 )) && S_ZRAM_RATIO=$(awk -v o="$orig" -v u="$used" 'BEGIN{printf "%.1f", o/u}')
}

fisio::cek::_oom_guard() {
  local p
  for p in earlyoom nohang systemd-oomd; do
    if pgrep -x "$p" >/dev/null 2>&1; then S_OOM_GUARD=$p; return; fi
  done
  S_OOM_GUARD=""
}

fisio::cek::_disks() {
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

fisio::cek::collect() {
  local top=${1:-5} key v line
  S_HOST=$(fisio::hostname)
  S_KERNEL=$(uname -sr)
  S_UPTIME=$(awk '{print int($1)}' /proc/uptime)
  S_CPU_THREADS=$(nproc 2>/dev/null || echo 1)
  # Inti fisik = pasangan unik (physical id, core id); tanpa info itu (mis. ARM) = jumlah utas.
  S_CPU_CORES=$(awk -F': *' '/^physical id/{p=$2} /^core id/{c[p":"$2]=1} END{print length(c)}' /proc/cpuinfo 2>/dev/null)
  (( ${S_CPU_CORES:-0} > 0 )) || S_CPU_CORES=$S_CPU_THREADS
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

  fisio::cek::_zram
  S_TEMP=$(fisio::cek::_temp)
  S_BAT_PCT="" S_BAT_STATUS=""
  fisio::cek::_battery
  fisio::cek::_oom_guard
  fisio::cek::_disks

  S_APPS=() S_CPU_PCT=0 S_TOP_CPU_APP="" S_TOP_CPU_PCT=0
  local sample apps
  sample=$(fisio::cek::_sample "${FISIO_SAMPLE_INTERVAL:-0.5}")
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

fisio::cek::advice() {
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

fisio::cek::_row() {
  # label persen warna detail
  local label=$1 pct=$2 color=$3 detail=$4 pctstr=${5:-"$2%"}
  printf '  %s%-9s%s %s %s%5s%s   %s%s%s\n' \
    "$C_BOLD" "$label" "$C_RESET" "$(fisio::ui::bar "$pct" 24 "$color")" \
    "$color$C_BOLD" "$pctstr" "$C_RESET" "$C_GRAY" "$detail" "$C_RESET"
}

fisio::cek::render() {
  local c detail
  fisio::ui::header "cek" "$S_HOST" "$S_KERNEL" "aktif $(fisio::duration "$S_UPTIME")"

  c=$(fisio::level_color "$S_CPU_PCT" 60 "$FISIO_WARN_CPU")
  detail="${S_CPU_CORES} inti"
  (( S_CPU_THREADS != S_CPU_CORES )) && detail+="/${S_CPU_THREADS} utas"
  # "AMD Ryzen 7 5825U with Radeon Graphics" → "Ryzen 7 5825U"
  local model
  model=$(sed -E 's/\((R|TM)\)//g; s/ with .*//; s/ CPU.*//; s/ [0-9]+-Core Processor//; s/^(AMD|Intel) //' <<<"$S_CPU_MODEL")
  fisio::cek::_row "CPU" "$S_CPU_PCT" "$c" "${model:+$model · }$detail · beban ${S_LOAD1} ${S_LOAD5} ${S_LOAD15}"

  c=$(fisio::level_color "$S_MEM_PCT" 70 "$FISIO_WARN_MEM")
  fisio::cek::_row "RAM" "$S_MEM_PCT" "$c" \
    "$(fisio::human_bytes "$S_MEM_USED") / $(fisio::human_bytes "$S_MEM_TOTAL")"

  if (( S_SWAP_TOTAL > 0 )); then
    c=$(fisio::level_color "$S_SWAP_PCT" 40 "$FISIO_WARN_SWAP")
    detail="$(fisio::human_bytes "$S_SWAP_USED") / $(fisio::human_bytes "$S_SWAP_TOTAL")"
    [[ -n "$S_ZRAM_RATIO" ]] && detail+=" · zram ${S_ZRAM_RATIO}× kompresi"
    fisio::cek::_row "Swap" "$S_SWAP_PCT" "$c" "$detail"
  fi

  if [[ -n "$S_TEMP" ]]; then
    c=$(fisio::level_color "$S_TEMP" 65 "$FISIO_WARN_TEMP")
    fisio::cek::_row "Suhu" "$S_TEMP" "$c" "CPU" "${S_TEMP}°C"
  fi

  if [[ -n "$S_BAT_PCT" ]]; then
    local inv=$((100 - S_BAT_PCT))
    c=$(fisio::level_color "$inv" 70 $((100 - FISIO_WARN_BATTERY)))
    fisio::cek::_row "Baterai" "$S_BAT_PCT" "$c" "$S_BAT_STATUS"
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
      fisio::cek::_row "$label" "$pct" "$c" \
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

fisio::cek::render_brief() {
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

fisio::cek::_json_str() {
  local s=$1
  s=${s//\\/\\\\} s=${s//\"/\\\"}
  printf '"%s"' "$s"
}

fisio::cek::render_json() {
  local d mnt used total pct a name mem cpu cnt sep lvl msg
  printf '{\n'
  printf '  "host": %s,\n' "$(fisio::cek::_json_str "$S_HOST")"
  printf '  "kernel": %s,\n' "$(fisio::cek::_json_str "$S_KERNEL")"
  printf '  "uptime_seconds": %d,\n' "$S_UPTIME"
  printf '  "cpu": {"percent": %d, "cores": %d, "threads": %d, "model": %s, "load": [%s, %s, %s]},\n' \
    "$S_CPU_PCT" "$S_CPU_CORES" "$S_CPU_THREADS" "$(fisio::cek::_json_str "$S_CPU_MODEL")" "$S_LOAD1" "$S_LOAD5" "$S_LOAD15"
  printf '  "memory": {"total": %d, "used": %d, "percent": %d},\n' "$S_MEM_TOTAL" "$S_MEM_USED" "$S_MEM_PCT"
  printf '  "swap": {"total": %d, "used": %d, "percent": %d, "zram_ratio": %s},\n' \
    "$S_SWAP_TOTAL" "$S_SWAP_USED" "$S_SWAP_PCT" "${S_ZRAM_RATIO:-null}"
  printf '  "temperature_c": %s,\n' "${S_TEMP:-null}"
  if [[ -n "$S_BAT_PCT" ]]; then
    printf '  "battery": {"percent": %d, "status": %s},\n' "$S_BAT_PCT" "$(fisio::cek::_json_str "$S_BAT_STATUS")"
  else
    printf '  "battery": null,\n'
  fi
  printf '  "oom_guard": %s,\n' "$( [[ -n "$S_OOM_GUARD" ]] && fisio::cek::_json_str "$S_OOM_GUARD" || echo null)"
  printf '  "disks": ['
  sep=""
  for d in "${S_DISKS[@]}"; do
    IFS=$'\t' read -r mnt used total pct <<<"$d"
    printf '%s\n    {"mount": %s, "used": %d, "total": %d, "percent": %d}' "$sep" "$(fisio::cek::_json_str "$mnt")" "$used" "$total" "$pct"
    sep=","
  done
  printf '\n  ],\n  "top_apps": ['
  sep=""
  for a in "${S_APPS[@]}"; do
    IFS=$'\t' read -r name mem cpu cnt <<<"$a"
    printf '%s\n    {"name": %s, "memory": %d, "cpu_percent": %s, "processes": %d}' "$sep" "$(fisio::cek::_json_str "$name")" "$mem" "$cpu" "$cnt"
    sep=","
  done
  printf '\n  ],\n  "advice": ['
  sep=""
  for a in "${S_ADVICE[@]}"; do
    lvl=${a%%|*} msg=${a#*|}
    printf '%s\n    {"level": %s, "message": %s}' "$sep" "$(fisio::cek::_json_str "$lvl")" "$(fisio::cek::_json_str "$msg")"
    sep=","
  done
  printf '\n  ]\n}\n'
}

# ---------------------------------------------------------------------------
# Proses
# ---------------------------------------------------------------------------

# fisio::cek::_procs [SARING] [PERSIS]
# Keluaran: pid<TAB>pengguna<TAB>byte<TAB>cpu%<TAB>nama<TAB>perintah, memori terbesar dulu.
# PERSIS=1: nama proses harus sama (dipakai untuk menghentikan, seperti pkill -x).
fisio::cek::_procs() {
  local filter=${1,,} exact=${2:-0}
  awk -v f="$filter" -v exact="$exact" '
    FNR == NR {
      if ($0 ~ /^PROC\t/) { split($0, a, "\t"); comm[a[2]] = a[3]; mem[a[2]] = a[4]; cpu[a[2]] = a[5] }
      next
    }
    {
      pid = $1; user = $2
      if (!(pid in comm)) next
      args = $0; sub(/^ *[0-9]+ +[^ ]+ +/, "", args)
      lc = tolower(comm[pid])
      if (f != "") {
        if (exact) { if (lc != f && !(length(lc) == 15 && index(f, lc) == 1)) next }  # comm terpotong 15 huruf
        else if (index(lc, f) == 0 && index(tolower(args), f) == 0) next
      }
      printf "%s\t%s\t%d\t%s\t%s\t%s\n", pid, user, mem[pid], cpu[pid], comm[pid], args
    }' <(fisio::cek::_sample "${FISIO_SAMPLE_INTERVAL:-0.5}") <(ps -eo pid=,user:32=,args= 2>/dev/null) |
    sort -t$'\t' -k3,3nr
}

# fisio::cek::proses [SARING] [PERSIS]  — tabel proses, lalu tawarkan untuk menghentikan.
fisio::cek::proses() {
  local filter=$1 exact=${2:-0} line pid user mem cpu cmd m maxc reply
  local -a rows=() pids=()
  mapfile -t rows < <(fisio::cek::_procs "$filter" "$exact")
  fisio::ui::header "cek" "${#rows[@]} proses${filter:+ · $filter}"
  if (( ${#rows[@]} == 0 )); then
    fisio::ok "Tidak ada proses yang cocok."
    echo
    return 1
  fi
  maxc=$(( $(fisio::term_width) - 44 ))
  printf '  %s%-8s %-10s %8s %6s  %s%s\n' "$C_GRAY" "PID" "Pengguna" "Memori" "CPU" "Perintah" "$C_RESET"
  for line in "${rows[@]}"; do
    IFS=$'\t' read -r pid user mem cpu _ cmd <<<"$line"
    pids+=("$pid")
    # Tanpa fork per baris: daftar penuh bisa ratusan proses.
    if (( mem >= 1073741824 )); then printf -v m '%d.%d GB' $((mem >> 30)) $(( (mem % 1073741824) * 10 >> 30 ))
    elif (( mem >= 1048576 )); then printf -v m '%d MB' $((mem >> 20))
    else printf -v m '%d KB' $((mem >> 10)); fi
    local exe=${cmd%% *} rest=""
    [[ "$cmd" == *" "* ]] && rest=" ${cmd#* }"
    cmd="${exe##*/}$rest"
    (( ${#cmd} > maxc )) && cmd="${cmd:0:maxc-1}…"
    (( ${#user} > 10 )) && user="${user:0:9}…"
    printf '  %s%-8s%s %-10s %8s %5s%%  %s%s%s\n' "$C_TEAL" "$pid" "$C_RESET" "$user" "$m" "$cpu" "$C_GRAY" "$cmd" "$C_RESET"
  done
  echo
  if ! fisio::is_tty || [[ "${FISIO_YES:-0}" == 1 ]]; then
    fisio::hint "Hentikan: fisio cek --matikan <PID|NAMA>"
    echo
    return 0
  fi
  printf '  %sPID yang mau dihentikan (pisahkan spasi), %ssemua%s%s, atau Enter untuk batal:%s ' \
    "$C_GRAY" "$C_RESET$C_BOLD" "$C_RESET" "$C_GRAY" "$C_RESET"
  read -r reply </dev/tty || return 0
  case "$reply" in
    "") return 0 ;;
    semua | all) fisio::cek::matikan 0 "${pids[@]}" ;;
    *)
      local -a picked
      read -r -a picked <<<"$reply"
      fisio::cek::matikan 0 "${picked[@]}" ;;
  esac
}

# fisio::cek::matikan <paksa 0|1> <PID|NAMA>...  — minta konfirmasi sekali, lalu hentikan.
fisio::cek::matikan() {
  local force=$1 t pid n rc=0 names=""
  shift
  local -a targets=() pids=()
  for t in "$@"; do
    if [[ "$t" =~ ^[0-9]+$ ]]; then targets+=("$t"); continue; fi
    mapfile -t pids < <(fisio::cek::_procs "$t" 1 | cut -f1)
    (( ${#pids[@]} )) || fisio::warn "Tidak ada proses bernama '$t'."
    targets+=("${pids[@]}")
  done
  pids=()
  for pid in "${targets[@]}"; do
    if (( pid <= 1 || pid == $$ || pid == BASHPID )); then fisio::warn "PID $pid dilewati (dilindungi)."; continue; fi
    [[ -d /proc/$pid ]] || { fisio::warn "PID $pid tidak ada."; continue; }
    pids+=("$pid")
    n=$(cat "/proc/$pid/comm" 2>/dev/null)
    [[ " $names " == *" $n "* ]] || names+="${names:+ }$n"
  done
  (( ${#pids[@]} )) || return 1
  fisio::confirm "Hentikan ${#pids[@]} proses (${names// /, })?" || { fisio::hint "Dibiarkan berjalan."; return 0; }
  for pid in "${pids[@]}"; do
    [[ -d /proc/$pid ]] || continue  # anak proses ikut berhenti bersama induknya
    fisio::port::kill_pid "$pid" "$force" || rc=1
  done
  return "$rc"
}

# Setelah laporan di terminal: pilih aplikasi → semua prosesnya.
fisio::cek::_tawar() {
  local a name mem pick
  local -a items=("Selesai"$'\t')
  for a in "${S_APPS[@]}"; do
    IFS=$'\t' read -r name mem _ <<<"$a"
    items+=("$(printf '%-22s  %s' "$name" "$(fisio::human_bytes "$mem")")"$'\t'"$name")
  done
  items+=("Semua proses"$'\t'"*")
  pick=$(fisio::ui::choose "Lihat proses aplikasi?" -- "${items[@]}") || return 0
  case "$pick" in
    "") ;;
    "*") fisio::cek::proses "" ;;
    *) fisio::cek::proses "$pick" 1 ;;
  esac
  return 0
}

# ---------------------------------------------------------------------------
# Titik masuk
# ---------------------------------------------------------------------------

fisio::cmd::cek() {
  local mode=normal interval=2 top=5 force=0
  local -a words=()
  while (( $# )); do
    case "$1" in
      -w | --pantau | --watch)
        mode=watch
        if [[ "${2:-}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then interval=$2; shift; fi ;;
      -r | --ringkas | --brief) mode=brief ;;
      -j | --json) mode=json ;;
      -n | --top) top=${2:?butuh angka}; shift ;;
      -p | --proses | --processes) mode=proses ;;
      -k | --matikan | --kill) mode=matikan ;;
      -f | --paksa | --force) force=1 ;;
      -h | --help) fisio::cek::help; return ;;
      -*) fisio::die "Opsi tidak dikenal: $1 (lihat 'fisio cek --help')" ;;
      *) words+=("$1") ;;
    esac
    shift
  done
  if (( ${#words[@]} )) && [[ "$mode" != proses && "$mode" != matikan ]]; then
    fisio::die "Argumen tidak dikenal: ${words[0]} (lihat 'fisio cek --help')"
  fi

  case "$mode" in
    brief) FISIO_SAMPLE_INTERVAL=0.3 fisio::cek::collect "$top"; fisio::cek::render_brief ;;
    json) fisio::cek::collect "$top"; fisio::cek::advice; fisio::cek::render_json ;;
    watch)
      trap 'printf "\e[?25h\n"; exit 0' INT TERM
      printf '\e[?25l'
      while :; do
        fisio::cek::collect "$top"
        fisio::cek::advice
        local frame
        frame=$(fisio::cek::render)
        printf '\e[H\e[2J%s\n  %sDiperbarui tiap %ss · Ctrl+C untuk keluar%s\n' \
          "$frame" "$C_GRAY" "$interval" "$C_RESET"
        sleep "$interval"
      done ;;
    proses) fisio::cek::proses "${words[*]}" ;;
    matikan)
      (( ${#words[@]} )) || fisio::die "Sebutkan PID atau nama, mis: fisio cek --matikan brave"
      fisio::cek::matikan "$force" "${words[@]}" ;;
    *)
      fisio::cek::collect "$top"; fisio::cek::advice; fisio::cek::render
      if fisio::is_tty && [[ "${FISIO_YES:-0}" != 1 ]] && (( ${#S_APPS[@]} )); then fisio::cek::_tawar; fi ;;
  esac
}
