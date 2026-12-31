# Supabase e-MIRA

Project: `kxphqjokjtvgnrpnnzsp`

Integrasi aplikasi sudah aktif:

- Login memakai Supabase Auth.
- Profil, role, dan status akun tersimpan di `public.profiles`.
- Data e-MIRA tersimpan sebagai dokumen JSON di `public.app_state`.
- Perubahan data disinkronkan real-time ke perangkat lain.
- Pembuatan akun memakai `account_invites` + trigger Auth.

## Skema yang sudah dijalankan

1. [`setup.sql`](setup.sql) — tabel, RLS, trigger invite, dan Super User awal.
2. [`grants.sql`](grants.sql) — grant tabel untuk role `authenticated`.
3. [`delete-account.sql`](delete-account.sql) — fungsi hapus permanen akun Auth
   oleh Super User.
4. [`reset-password.sql`](reset-password.sql) — fungsi `reset_emira_password`
   untuk mengganti password akun dari dialog Atur Password. Panduan langkah
   demi langkah ada di [`RESET-PASSWORD-GUIDE.md`](RESET-PASSWORD-GUIDE.md).
5. [`app-access.sql`](app-access.sql) — kolom `access_emira` dan `access_grc`
   untuk otorisasi aplikasi per akun, beserta trigger profil/invite yang
   diperbarui.
6. [`realtime-profiles.sql`](realtime-profiles.sql) — mendaftarkan tabel
   `profiles` ke publikasi Supabase Realtime agar perubahan akun, role, status,
   dan akses langsung terkirim ke e-MIRA dan GRC yang sedang terbuka.
7. [`grc-cloud.sql`](grc-cloud.sql) — penyimpanan cloud GRC: tabel
   `grc_state` (data terkomit + revision), `grc_drafts` (draft per user),
   `grc_backups` (20 versi sebelumnya), view `grc_public_dashboard` untuk
   preview tanpa login, RLS, Realtime, RPC submit/restore, dan trigger backup.
   Jika cloud belum berisi data, localStorage lama akan dipindahkan menjadi
   draft saat login pertama; user perlu menekan **Submit Perubahan** untuk
   menjadikannya data resmi. Jika cloud sudah berisi data, data cloud dipakai.

Skrip-skrip tersebut idempoten. Setelah pembaruan workflow draft/submit/backup,
jalankan kembali [`grc-cloud.sql`](grc-cloud.sql) agar kolom `revision`,
`grc_drafts`, `grc_backups`, trigger, dan RPC baru terpasang.

## Konfigurasi Auth

- Provider Email aktif.
- **Confirm email dimatikan** karena email Auth bersifat internal:
  `<username>@emira.local`.
- Public signup tetap aktif di level Auth, tetapi trigger hanya mengizinkan
  pendaftaran yang memiliki baris di `account_invites`.
- Jangan mengaktifkan anonymous sign-in.

## Akun awal

- Username: `superuseradmin`
- Email Auth internal: `superuseradmin@emira.local`
- Profil: role `superuser`, status `active`

Password Super User dikelola melalui e-MIRA → **Akun Saya** atau Dashboard
Supabase.

## Akun uji yang perlu dibersihkan

Pengujian integrasi membuat satu akun uji yang sekarang **nonaktif**:

```text
username : uji.integrasi
email    : uji.integrasi@emira.local
status   : inactive
```

Profilnya masih tampil sebagai akun nonaktif. Untuk menghapusnya permanen:

1. Buka **Authentication → Users** di Dashboard Supabase.
2. Cari `uji.integrasi@emira.local`.
3. Hapus user tersebut; baris `profiles` akan ikut terhapus karena foreign key
   `on delete cascade`.

Setelah fungsi dari `delete-account.sql` terpasang, akun uji ini juga dapat
dihapus permanen melalui menu **Akun** di e-MIRA (login sebagai Super User).

## Perilaku aplikasi

- Login: username dipetakan ke `username@emira.local`.
- Akun baru: Admin/Super User membuat invite, lalu Supabase Auth membuat user.
- Password hanya diisi saat pembuatan akun; pengguna menggantinya sendiri lewat
  **Akun Saya**.
- Super User dapat membuka ikon mata pada kolom Password untuk **mengatur
  password baru**, bukan melihat password lama. Password baru ditampilkan satu
  kali untuk disalin.
- Fungsi `reset_emira_password` memperbarui hash Auth dan menghapus sesi aktif
  pengguna. Jalankan `reset-password.sql` sekali.
- Tombol **Hapus** di aplikasi menghapus user Supabase Auth permanen melalui
  fungsi `delete_emira_users`; profil ikut terhapus lewat cascade. Jalankan
  [`delete-account.sql`](delete-account.sql) sekali untuk memasang fungsi ini.
- Status **Nonaktif** tetap tersedia melalui Edit Akun untuk penghentian
  sementara tanpa menghapus user Auth.
- Akses ke e-MIRA dan Tracking Perizinan GRC dikelola dengan centang terpisah
  (`access_emira`, `access_grc`). Nilai default akun lama adalah `true` agar
  tidak langsung terkunci.
- Data lokal pada perangkat yang sudah memakai e-MIRA akan digabungkan ke
  `app_state` pada login pertama. Setelah itu cloud menjadi sumber utama.
- Pengaturan gateway notifikasi dan token tetap lokal per perangkat, belum
  disinkronkan ke cloud.
- RLS `app_state` mengizinkan semua user aktif membaca dan menyimpan workspace.
  Ini disesuaikan untuk tim internal tepercaya; pembatasan fitur tetap
  dilakukan oleh role di aplikasi.

## Kunci

- Project URL: `https://kxphqjokjtvgnrpnnzsp.supabase.co`
- Publishable key ada di
  [`apps/e-mira/supabase-config.js`](../apps/e-mira/supabase-config.js).

Publishable key aman dipakai di frontend selama RLS aktif. Jangan pernah
menaruh **service_role** key di aplikasi atau repositori.
