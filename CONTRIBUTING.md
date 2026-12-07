# Berkontribusi ke fisio

Terima kasih sudah mau membantu! 🎉

## Persiapan

```bash
git clone https://github.com/Raditt10/fisio.git
cd fisio
bin/fisio check          # jalankan langsung tanpa memasang
make check               # shellcheck + test suite
```

Butuh [ShellCheck](https://www.shellcheck.net/) untuk `make lint`. Untuk `make preview` (membuat ulang gambar dokumentasi) dibutuhkan Python 3 + Pillow.

## Pedoman kode

- **Bash ≥ 4**, tanpa dependensi wajib di luar perkakas standar Linux.
- Fungsi diberi namespace: `fisio::<modul>::<nama>`. Perintah baru masuk sebagai `lib/commands/<nama>.sh` dengan titik masuk `fisio::cmd::<nama>` dan didaftarkan di `fisio::dispatch`.
- Pesan dan UI ke **stderr**. **stdout** hanya untuk data (path, JSON, angka) agar mudah diskrip.
- Semua yang menghapus atau memindahkan file **wajib** punya mode uji, konfirmasi, dan melewati `fisio::safe_path` / `fisio::safe_rm`.
- Teks antarmuka (perintah, opsi, dan semua keluaran) berbahasa Inggris yang singkat dan ramah. Dokumentasi tetap berbahasa Indonesia.
- Kode harus lolos `shellcheck` tanpa peringatan.

## Test

Test ada di `tests/run.sh` (tanpa framework). Tambahkan fungsi `test_<modul>_<perilaku>`, maka ia akan otomatis dijalankan:

```bash
bash tests/run.sh            # semua
bash tests/run.sh tidy       # hanya yang namanya mengandung "tidy"
```

Test berjalan dengan `HOME` sementara, jadi aman untuk berkas pribadimu.

## Pull request

1. Buat branch dari `main`.
2. Pastikan `make check` hijau.
3. Perbarui dokumentasi (`README.md`, `docs/panduan/`, `docs/fisio.1`) dan `CHANGELOG.md` bila perilaku berubah.
4. Jelaskan *mengapa* perubahan dibuat di deskripsi PR.
