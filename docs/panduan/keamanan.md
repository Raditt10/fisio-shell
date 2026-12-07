# 5. Keamanan & cara kerja

fisio dirancang agar **tidak pernah mengejutkan**. Bagian ini menjelaskan apa yang disentuh dan bagaimana ia menjaga datamu.

## Prinsip

1. **Pratinjau dulu.** `clean` dan `tidy` selalu menampilkan rencana dan meminta konfirmasi. Tersedia mode `--dry-run` yang dijamin tidak mengubah apa pun (diuji di test suite).
2. **Lokasi terdefinisi.** `clean` hanya menyentuh daftar path yang tertulis eksplisit di kode (`lib/commands/clean.sh`), tidak pernah hasil pencarian bebas, kecuali `node_modules` yang namanya diverifikasi sebelum dihapus.
3. **Penjaga path.** Setiap penghapusan rekursif melewati `fisio::safe_path`, yang menolak path kosong, relatif, `/`, `$HOME`, `/home`, `/root`, `/usr`, `/etc`, `/var`, `/bin`, `/lib`, dan `/opt`.
4. **Bisa dipulihkan.** `tidy --old` memindahkan file ke **Tong Sampah** (via `gio trash` atau implementasi spesifikasi freedesktop). `tidy` bisa dibatalkan dengan `--undo`.
5. **sudo seminimal mungkin.** Hanya target `apt`, `journal`, dan `snap` yang memakai sudo, dan hanya bila kamu memilihnya. Kata sandi diminta sekali di depan (`sudo -v`). Jika gagal, target tersebut dilewati.
6. **Penghentian sopan.** `port` mengirim SIGTERM dulu dan baru menawarkan SIGKILL bila proses tidak berhenti dalam 5 detik.
7. **Tanpa jaringan.** fisio tidak pernah menghubungi internet. Satu-satunya akses jaringan adalah `git clone` oleh pemasang saat dijalankan lewat `curl`.

## Hal yang tidak pernah disentuh

- Volume Docker (`docker system prune` tanpa `--volumes`)
- Cache browser, kecuali kamu memilih target `browser`
- File tersembunyi, subfolder, dan unduhan yang belum selesai saat merapikan
- Folder di luar daftar target `clean`

## Melaporkan celah keamanan

Lihat [SECURITY.md](../../SECURITY.md).
