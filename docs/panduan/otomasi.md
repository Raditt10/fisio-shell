# 4. Otomasi & integrasi

## Status bar

`fisio check --brief` mencetak satu baris yang ringan (±0,4 detik):

```
CPU 12% · RAM 64% · Swap 27% · Disk 68% · 75°C · Bat 97%
```

**i3status / i3blocks**

```ini
[fisio]
command=fisio --no-color check --brief
interval=10
```

**polybar**

```ini
[module/fisio]
type = custom/script
exec = fisio --no-color check --brief
interval = 10
```

**tmux**

```tmux
set -g status-right '#(fisio --no-color check --brief)'
set -g status-interval 10
```

## JSON untuk skrip

```bash
# Kirim notifikasi bila RAM di atas 90%
pct=$(fisio check --json | jq '.memory.percent')
(( pct > 90 )) && notify-send "RAM ${pct}%" "$(fisio check --json | jq -r '.top_apps[0].name') paling boros"

# Tampilkan semua saran
fisio check --json | jq -r '.advice[].message'
```

## Jadwal

**Rapikan Downloads setiap hari** (systemd user timer, aman dari laptop yang sedang mati karena `Persistent=true`):

```bash
fisio tidy --schedule install
fisio tidy --schedule status
fisio tidy --schedule remove
```

**Bersih-bersih mingguan tanpa sudo** dengan cron:

```cron
# Setiap Minggu pukul 10.00: Tong Sampah, thumbnail, cache developer, node_modules lama
0 10 * * 0  $HOME/.local/bin/fisio -y --no-color clean --only trash,thumbnails,devcache,node_modules >> $HOME/.local/state/fisio/clean.log 2>&1
```

## Alur kerja developer

```bash
# Jalankan dev server di port bebas
npm run dev -- --port "$(fisio port --free 5173)"

# "EADDRINUSE: address already in use :::3000"?
fisio port 3000 --kill

# Lompat ke proyek lalu buka editor
fp toko && code .
```

## Alias yang berguna

```bash
alias fc='fisio check'
alias fcl='fisio clean'
alias fw='fisio check --watch 1'
alias kp='fisio port'          # "kill port"
```
