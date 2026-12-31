# Panduan Upload PROJIC/e-MIRA/GRC ke Cloudflare Pages

Terakhir diperbarui: 30 Desember 2026

## Status project

- Repository GitHub: `adminprojectcilacap/PROJIC`
- Branch production: `main`
- Cloudflare Pages project: `projic`
- Situs production: <https://projic.pages.dev/>
- Folder situs di repository: `WebSite_ProjectRnP/`
- Build output directory: `WebSite_ProjectRnP`

URL production saat ini:

```text
https://projic.pages.dev/                                  → portal PROJIC
https://projic.pages.dev/apps/e-mira/                      → e-MIRA
https://projic.pages.dev/apps/tracking-perizinan-grc/      → Tracking Perizinan GRC
```

> Jangan memakai URL lama `/WebSite_ProjectRnP/...`; path tersebut sekarang
> cenderung menampilkan halaman portal. Gunakan path `/apps/...` di atas.

## Sebelum upload

Fitur akun membutuhkan migrasi database. Jalankan **sekali** di Supabase SQL
Editor:

<https://supabase.com/dashboard/project/kxphqjokjtvgnrpnnzsp/sql/new>

Copy seluruh isi [supabase/app-access.sql](supabase/app-access.sql), lalu klik
**Run**. Setelah itu jalankan juga
[supabase/realtime-profiles.sql](supabase/realtime-profiles.sql) agar perubahan
akun/role/akses langsung tersinkron, dan
[supabase/grc-cloud.sql](supabase/grc-cloud.sql) untuk draft, submit, backup,
dan penyimpanan cloud data GRC. Script ini aman dijalankan ulang pada project
yang sudah memiliki tabel GRC lama. Hasil yang benar:

```text
Success. No rows returned
```

Setelah SQL dijalankan, login pertama kali dari browser yang berisi data GRC
terbaru. Jika cloud belum berisi data, data GRC lokal akan menjadi draft cloud
lalu salinan lokal dihapus. Buka **Submit Perubahan**, centang konfirmasi, lalu
tekan **YA, GANTI DATA** agar draft menjadi data resmi. Lakukan ini sebelum user
lain login agar data yang dipindahkan adalah versi terbaru. Setelah submit,
Preview Dashboard tanpa login akan menampilkan ringkasan dari data cloud
tersebut. Jika cloud sudah berisi data, data lokal lama tidak dipakai.

Tanpa migrasi ini, penyimpanan akun akan gagal dengan pesan seperti:

```text
Could not find the 'access_emira' column of 'profiles' in the schema cache
```

## File yang perlu diupload

Perubahan terbaru ada pada:

```text
WebSite_ProjectRnP/apps/e-mira/index.html
WebSite_ProjectRnP/apps/tracking-perizinan-grc/index.html
```

Opsional, agar dokumentasi dan migrasi ikut tersimpan di repository:

```text
WebSite_ProjectRnP/supabase/app-access.sql
WebSite_ProjectRnP/supabase/setup.sql
WebSite_ProjectRnP/README.md
WebSite_ProjectRnP/DEPLOY-CLOUDFLARE.md
```

Jangan mengupload folder `WebSite_ProjectRnP` ke dalam folder
`WebSite_ProjectRnP`; upload **isi file** ke path yang sama agar tidak menjadi
`WebSite_ProjectRnP/WebSite_ProjectRnP/...`.

## Cara A — Upload lewat GitHub (disarankan)

Cloudflare sudah terhubung ke repository, jadi commit ke `main` akan memicu
deployment otomatis.

1. Buka <https://github.com/adminprojectcilacap/PROJIC>.
2. Buka folder:
   ```text
   WebSite_ProjectRnP/apps/e-mira/
   ```
3. Klik **Add file → Upload files**.
4. Drag file lokal:
   ```text
   /Users/hanggaadisasongko/Documents/WebSite_ProjectRnP/apps/e-mira/index.html
   ```
   ke area upload. Pastikan namanya tetap `index.html` dan berada di folder
   `apps/e-mira`, bukan di root repository.
5. Isi commit message, misalnya:
   ```text
   Update e-MIRA: otorisasi aplikasi dan akses akun
   ```
6. Pilih **Commit directly to the main branch**, lalu **Commit changes**.
7. Ulangi langkah 2–6 untuk:
   ```text
   WebSite_ProjectRnP/apps/tracking-perizinan-grc/index.html
   ```
8. Setelah commit, Cloudflare akan otomatis membuat deployment baru. Tunggu
   sampai status di **Workers & Pages → projic → Deployments** menjadi
   **Success**.

Jika memakai Git di komputer:

```bash
git clone https://github.com/adminprojectcilacap/PROJIC.git
cd PROJIC
# copy file terbaru ke WebSite_ProjectRnP/apps/e-mira/index.html dan
# WebSite_ProjectRnP/apps/tracking-perizinan-grc/index.html
git add WebSite_ProjectRnP/apps/e-mira/index.html \
        WebSite_ProjectRnP/apps/tracking-perizinan-grc/index.html
git commit -m "Update e-MIRA access and GRC change log"
git push origin main
```

## Cara B — Wrangler direct upload (opsional)

Cara ini mengunggah langsung isi folder situs tanpa lewat GitHub. Isi folder
ini adalah situs lengkap:

```bash
cd /Users/hanggaadisasongko/Documents/WebSite_ProjectRnP
npx wrangler@latest login
npx wrangler@latest pages deploy . --project-name=projic --branch main
```

Perintah di atas mengunggah isi folder saat ini (`index.html`, `apps/`,
`assets/`, dan seterusnya) ke production. Jalankan dari folder
`WebSite_ProjectRnP`, **bukan** dari folder induknya.

Direct upload tidak mengubah commit GitHub. Jika nanti ada commit GitHub,
deployment GitHub dapat menggantikan hasil direct upload. Gunakan Cara A jika
ingin repository dan deployment selalu sama.

## Pengaturan Cloudflare yang harus benar

Buka **Cloudflare Dashboard → Workers & Pages → projic → Settings → Build &
deployments**:

| Pengaturan | Nilai |
|---|---|
| Production branch | `main` |
| Root directory | kosong |
| Build command | `node -e "const fs=require('fs');fs.writeFileSync('WebSite_ProjectRnP/version.json',JSON.stringify({version:process.env.CF_PAGES_COMMIT_SHA||String(Date.now())}))"` |
| Build output directory | `WebSite_ProjectRnP` |
| Framework preset | None |
| Automatic deployments | aktif |

Jika build output diubah, simpan pengaturan lalu buat commit baru atau deploy
ulang. Root situs sekarang sudah menampilkan portal, jadi konfigurasi output
yang benar adalah `WebSite_ProjectRnP`.

## Verifikasi setelah deploy

Buka dengan hard refresh (`Ctrl/Cmd + Shift + R`) atau mode incognito:

1. <https://projic.pages.dev/> — portal terbuka.
2. <https://projic.pages.dev/apps/e-mira/> — login e-MIRA.
3. Login sebagai Super User, buka **Akun**, lalu **Edit** akun. Harus ada
   bagian **Akses aplikasi** dengan centang **e-MIRA** dan **Tracking Perizinan
   GRC**.
4. <https://projic.pages.dev/apps/tracking-perizinan-grc/> — login GRC.
5. Di topbar GRC harus ada tombol **Log-Update** di kanan **Reset**; klik untuk
   melihat riwayat perubahan dan tombol **Reset Log** (untuk Admin/Super User).
6. Biarkan GRC idle sesuai batas e-MIRA (misalnya 5 menit) untuk memastikan
   dialog peringatan dan logout otomatis muncul.
7. Di halaman login GRC, klik **Preview Dashboard**; pastikan ringkasan status
   tampil tanpa login dan tombol **Tutup Preview** berfungsi.

Label versi e-MIRA tetap:

```text
V.1.0 · Cloud
```

## Update versi otomatis

File `version.json` di root situs dipakai untuk mendeteksi deployment baru.
Build command di atas menulis ulang file itu dengan commit SHA Cloudflare
setiap kali deploy. Jika build command tidak diisi, update `version.json` secara
manual setiap kali upload kode.

Tab e-MIRA/GRC yang sedang terbuka memeriksa `version.json` setiap 60 detik dan
saat tab difokuskan. Jika versi berubah, halaman dimuat ulang otomatis. File
`_headers` menambahkan `Cache-Control: no-store` untuk halaman aplikasi dan
`version.json`.

Catatan rollout pertama: tab yang sudah memakai kode lama belum memiliki
pemeriksaan versi, jadi perlu **satu kali** reload setelah fitur ini diupload.
Setelah itu update berikutnya berjalan otomatis.

## Masalah umum

- **Root `https://projic.pages.dev/` 404**: build output directory belum
  menunjuk ke `WebSite_ProjectRnP`. Perbaiki di Settings, lalu commit ulang.
- **`/WebSite_ProjectRnP/` menampilkan portal**: gunakan `/apps/e-mira/` dan
  `/apps/tracking-perizinan-grc/`.
- **Perubahan tidak terlihat**: cek commit hash di Cloudflare Deployments,
  pastikan status Success, lalu hard refresh. Bisa juga buka incognito.
- **Gagal simpan akun: `access_emira` tidak ditemukan**: jalankan
  `supabase/app-access.sql` di Supabase SQL Editor.
- **Login GRC: data cloud belum dapat dimuat**: jalankan
  `supabase/grc-cloud.sql` di Supabase SQL Editor, lalu coba login lagi.
- **Preview tanpa login kosong**: belum ada data cloud yang disubmit. Login dari
  browser yang berisi data GRC terbaru, lalu tekan **Submit Perubahan** untuk
  menjadikan draft sebagai data resmi.
- **Gagal mengubah Super User terakhir**: sistem menolak menurunkan Super User
  terakhir. Promosikan atau buat Super User aktif lain terlebih dahulu.
- **Hanya Admin yang login**: Admin hanya dapat menambah akun User. Perubahan
  role akun yang sudah ada harus dilakukan Super User.

## Catatan

- Cloudflare Pages dipakai untuk production saat ini. Konfigurasi Netlify
  (`netlify.toml`) masih ada, tetapi deployment aktif yang diperiksa adalah
  Cloudflare.
- Login, akun, dan data e-MIRA tetap memakai Supabase. Memindahkan hosting tidak
  memindahkan data.
- Data dan Log-Update GRC disimpan di Supabase `grc_state`; perubahan user
  masuk ke `grc_drafts` dan baru disiarkan realtime setelah **Submit Perubahan**
  dikonfirmasi. Backup 20 versi disimpan di `grc_backups` dan dapat direstore
  Super User setelah menjalankan `supabase/grc-cloud.sql`.
- Panduan resmi Cloudflare:
  [Git integration](https://developers.cloudflare.com/pages/get-started/git-integration/)
  dan [Direct Upload](https://developers.cloudflare.com/pages/get-started/direct-upload/).
