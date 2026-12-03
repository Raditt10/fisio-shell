# 4. Otomasi & integrasi

## Status bar

`fisio sehat --ringkas` mencetak satu baris yang ringan (±0,4 detik):

```
CPU 12% · RAM 64% · Swap 27% · Disk 68% · 75°C · Bat 97%
```

**i3status / i3blocks**

```ini
[fisio]
command=fisio --no-color sehat --ringkas
interval=10
```

**polybar**

```ini
[module/fisio]
type = custom/script
exec = fisio --no-color sehat --ringkas
interval = 10
```

**tmux**

```tmux
set -g status-right '#(fisio --no-color sehat --ringkas)'
set -g status-interval 10
```

## JSON untuk skrip

```bash
# Kirim notifikasi bila RAM di atas 90%
pct=$(fisio sehat --json | jq '.memory.percent')
(( pct > 90 )) && notify-send "RAM ${pct}%" "$(fisio sehat --json | jq -r '.top_apps[0].name') paling boros"

# Tampilkan semua saran
fisio sehat --json | jq -r '.advice[].message'
```

## Jadwal

**Rapikan Downloads setiap hari** (systemd user timer, aman dari laptop yang sedang mati karena `Persistent=true`):

```bash
fisio rapikan --jadwal pasang
fisio rapikan --jadwal status
fisio rapikan --jadwal hapus
```

**Bersih-bersih mingguan tanpa sudo** dengan cron:

```cron
# Setiap Minggu pukul 10.00: Tong Sampah, thumbnail, cache developer, node_modules lama
0 10 * * 0  $HOME/.local/bin/fisio -y --no-color bersih --hanya trash,thumbnails,devcache,node_modules >> $HOME/.local/state/fisio/bersih.log 2>&1
```

## Alur kerja developer

```bash
# Jalankan dev server di port bebas
npm run dev -- --port "$(fisio port --bebas 5173)"

# "EADDRINUSE: address already in use :::3000"?
fisio port 3000 --matikan

# Lompat ke proyek lalu buka editor
fp toko && code .
```

## Alias yang berguna

```bash
alias sehat='fisio sehat'
alias bersih='fisio bersih'
alias pantau='fisio sehat --pantau 1'
alias kp='fisio port'          # "kill port"
```
