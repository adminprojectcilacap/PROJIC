# Panduan menjalankan `reset-password.sql`

Panduan ini memasang fungsi `reset_emira_password` di Supabase. Fungsi tersebut
dipakai oleh ikon mata pada kolom **Password** di e-MIRA.

Fungsi ini **mengganti** password lama, bukan menampilkannya. Password lama
berupa hash satu arah dan tidak dapat dibaca kembali.

## 1. Prasyarat

- Project Supabase `kxphqjokjtvgnrpnnzsp` sedang **aktif**, bukan paused.
- Anda sudah login ke Dashboard Supabase dengan akun pemilik project.
- Skema awal e-MIRA sudah dijalankan (`setup.sql`), sehingga tabel `profiles`
  dan fungsi `is_emira_superuser()` tersedia.
- Akun e-MIRA yang dipakai untuk mengatur password adalah **Super User**.

Jika project paused, buka Dashboard dan klik **Resume project** terlebih dahulu.

## 2. Buka SQL Editor

Buka:

<https://supabase.com/dashboard/project/kxphqjokjtvgnrpnnzsp/sql/new>

Atau:

```text
Dashboard Supabase → project e-MIRA → SQL Editor → New query
```

## 3. Salin dan jalankan skrip

1. Buka berkas [reset-password.sql](reset-password.sql).
2. Salin **seluruh isi** berkas.
3. Tempel ke SQL Editor.
4. Klik **Run**.

Hasil yang benar:

```text
Success. No rows returned
```

Pesan itu normal karena skrip membuat fungsi, bukan mengembalikan baris data.

## 4. Verifikasi fungsi

Jalankan query berikut di SQL Editor:

```sql
select
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  p.prosecdef as security_definer
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'reset_emira_password';
```

Hasil yang diharapkan: satu baris.

```text
function_name        : reset_emira_password
arguments            : target_id uuid, new_password text
security_definer     : true
```

Jika belum muncul, tunggu beberapa detik lalu jalankan ulang query. PostgREST
kadang perlu waktu memperbarui schema cache. Jika masih belum ada:

```sql
notify pgrst, 'reload schema';
```

## 5. Uji dari e-MIRA

Gunakan akun uji terlebih dahulu, jangan langsung mengganti password
`superuseradmin`.

1. Login ke e-MIRA sebagai **Super User**.
2. Buka menu **Akun**.
3. Pastikan kolom **Password** dan ikon mata muncul.
4. Klik ikon mata pada akun uji.
5. Isi password baru minimal 6 karakter dan konfirmasi.
6. Klik **Simpan Password**.
7. Dialog **Password Berhasil Diubah** muncul.
8. Klik **Salin Password** dan simpan di tempat aman.
9. Logout, lalu login sebagai akun uji memakai password baru.

Password lama tidak akan berlaku lagi. Sesi aktif akun tersebut juga dihapus,
sehingga perangkat lain harus login ulang.

## 6. Jika terjadi error

| Pesan | Penyebab | Tindakan |
|---|---|---|
| `function ... does not exist` | Skrip belum dijalankan atau project salah | Jalankan `reset-password.sql` di project yang benar |
| `permission denied for function` | Grant belum masuk | Jalankan ulang bagian grant di skrip |
| `Hanya Super User...` | Akun login bukan Super User atau statusnya nonaktif | Login sebagai Super User aktif |
| `Password minimal 6 karakter` | Password terlalu pendek | Gunakan minimal 6 karakter; disarankan 12+ |
| `Akun Auth tidak ditemukan` | Profil ada tetapi user Auth sudah tidak ada | Hapus/recreate akun tersebut |
| `Akun ini nonaktif` | Status profil nonaktif | Aktifkan lewat Edit Akun |
| `Failed to fetch` | Project paused atau koneksi bermasalah | Resume project / cek internet |
| Ikon mata tidak muncul | Halaman masih versi lama atau login sebagai Admin | Deploy versi terbaru, login sebagai Super User, hard refresh |

## 7. Catatan keamanan

- Fungsi berjalan sebagai `security definer` dan memeriksa
  `public.is_emira_superuser()` sebelum mengubah apa pun.
- Password dikirim melalui HTTPS ke Supabase; tidak disimpan di browser,
  `localStorage`, atau tabel aplikasi.
- Password baru hanya ditampilkan sekali untuk disalin.
- Fungsi melakukan pembaruan langsung pada `auth.users`, bukan melalui Supabase
  Admin API. Ini adalah pendekatan yang dipakai aplikasi ini; jika Supabase
  mengubah struktur internal Auth, fungsi dapat memerlukan penyesuaian.
- Untuk keamanan produksi yang lebih ketat, pertimbangkan Edge Function dengan
  Supabase Admin API dan `service_role` yang disimpan hanya di server.

## 8. Jangan menjalankan pada akun sendiri lebih dulu

Mengganti password Super User yang sedang dipakai akan menghapus sesi aktif.
Gunakan akun uji untuk memastikan fungsi bekerja. Untuk mengganti password
sendiri, gunakan menu **Akun Saya**.
