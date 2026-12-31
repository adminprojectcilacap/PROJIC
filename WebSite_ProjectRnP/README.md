# PROJIC

**Project Integrated Information and Application** — portal internal Fungsi
Project R&P Cilacap. PROJIC menjadi pintu masuk aplikasi internal, saat ini:

- **e-MIRA** — e-lektronik Manajemen Informasi Ruang & Agenda, dengan pemesanan ruang rapat **24 jam setiap hari**.
- **Tracking Perizinan GRC** — pemantauan status dan progres perizinan Green
  Refinery Cilacap. Akses masuk menggunakan akun e-MIRA melalui Supabase Auth.

Portal juga menampilkan waktu live WIB, informasi cuaca dari API BMKG, dan
prakiraan tiga hari.

## Akun dan penyimpanan cloud e-MIRA

e-MIRA memakai **Supabase** untuk autentikasi dan penyimpanan data. Login tetap
memakai **username + password**; di balik layar username dipetakan ke email
internal `username@emira.local`.

Saat membuat akun baru, kolom yang wajib diisi adalah **Nama Lengkap**,
**Username**, **Password**, dan **Nomor HP/WhatsApp**. Email bersifat opsional.
Nama lengkap dapat dipilih dari daftar **Nama Pekerja** melalui tombol panah di
kanan kolom. Memilih pekerja akan mengisi otomatis **nomor HP/WhatsApp, email,
fungsi, dan jabatan** dari data pekerja; semua kolom tetap dapat diubah manual.
Nama atau nomor HP yang tidak terdaftar tetap dapat diisi langsung.

Pilihan **Tipe akun** untuk akun baru berdefault **User**, dengan urutan pilihan:
**Super User**, **Admin**, dan **User**.
Password hanya diisi saat akun dibuat. Setelah itu pengguna dapat menggantinya
melalui **Akun Saya**. Admin dapat menambah akun **User**; edit, nonaktifkan,
dan pengelolaan tipe akun tetap hanya untuk Super User.

Form akun memiliki dua centang otorisasi aplikasi:

- **e-MIRA**
- **Tracking Perizinan GRC**

Super User dapat mengubah keduanya untuk akun lain. Admin dapat memilih keduanya
saat membuat akun User. User tidak dapat mengubah otorisasinya sendiri. Akun yang
tidak memiliki akses ke suatu aplikasi ditolak saat login ke aplikasi tersebut.
Jalankan [`supabase/app-access.sql`](supabase/app-access.sql) sekali untuk
menambahkan kolom akses ini, lalu
[`supabase/realtime-profiles.sql`](supabase/realtime-profiles.sql) agar
perubahan akun, role, status, dan akses langsung tampil pada user lain dan
pencabutan akses langsung logout.

Setelah akun berhasil dibuat, password ditampilkan **satu kali** dalam dialog
dengan tombol **Salin Password**. Password tidak disimpan di database,
`localStorage`, atau tabel akun, dan akan hilang saat dialog ditutup. Fitur
melihat password lama tidak tersedia karena Supabase Auth menyimpan password
sebagai hash satu arah.

Pada tabel **Akun**, Super User melihat kolom **Password** berisi tanda
tersamar dan ikon mata. Ikon mata tidak membuka password lama; ia membuka
dialog **Atur Password** untuk mengganti password akun menjadi password baru.
Password baru ditampilkan satu kali dengan tombol salin. Jalankan
[`supabase/reset-password.sql`](supabase/reset-password.sql) sekali agar fungsi
`reset_emira_password` tersedia.

Data e-MIRA disimpan pada tabel `app_state` di Supabase dan disinkronkan ke
semua perangkat. Perubahan dari perangkat lain diterima secara real-time.
`localStorage` hanya dipakai sebagai cache/fallback lokal.

**Simpan Pemesanan** memakai RPC server `emira_save_booking`, bukan autosave
seluruh dokumen. Jika dua user menyimpan pemesanan pada ruangan, tanggal, dan
jam yang sama hampir bersamaan, database memprosesnya berurutan dan pemesanan
yang datang belakangan ditolak dengan pesan bentrok. Jalankan
[`supabase/emira-booking-conflict.sql`](supabase/emira-booking-conflict.sql)
sekali di Supabase SQL Editor (instalasi baru sudah memuatnya di `setup.sql`).

Versi cloud ditandai **e-MIRA V.1.0 · Cloud** pada footer login, sidebar, dan
footer aplikasi. Jika perangkat masih menampilkan **V.1.0** tanpa label **Cloud**, browser
masih memuat berkas lama dan akun baru akan tersimpan lokal, bukan ke Supabase.

Berkas runtime e-MIRA:

```text
apps/e-mira/index.html
apps/e-mira/supabase-config.js     (disarankan)
assets/vendor/supabase.js          (disarankan)
```

Panduan upload dan perlindungan data pekerja ada di
[DEPLOY-E-MIRA.md](DEPLOY-E-MIRA.md).

Versi ini memiliki fallback konfigurasi inline dan CDN Supabase, sehingga
`index.html` saja tetap dapat login. Namun unggah ketiga berkas dengan struktur
folder yang benar agar tidak ada request 404 dan aplikasi tidak bergantung pada
CDN.

- Pada login pertama dari perangkat yang masih memiliki data lama, data lokal
  dan data cloud digabungkan agar pemesanan lama tidak hilang.
- Akun lama yang sebelumnya hanya tersimpan di `localStorage` tidak dapat
  dipindahkan password-nya. Akun tersebut perlu dibuat ulang melalui Supabase.
- Tombol **Hapus** di aplikasi menghapus user Supabase Auth secara permanen
  melalui RPC `delete_emira_users`. Fungsi ini harus dipasang sekali dengan
  menjalankan `supabase/delete-account.sql`. Status **Nonaktif** tetap tersedia
  melalui Edit Akun untuk penghentian sementara.
- Pengaturan gateway notifikasi dan token masih tersimpan lokal per perangkat,
  belum disinkronkan ke cloud.
- `app_state` dapat ditulis oleh semua user aktif. Pembatasan tombol dan role
  tetap dilakukan di aplikasi; model ini cocok untuk tim internal tepercaya.
- Aturan bentrok **Simpan Pemesanan** bersifat server-side. Perubahan data
  lain (pekerja, ruangan, fungsi, template) tetap memakai autosave dokumen;
  validasi bentrok jadwal hanya diterapkan pada pemesanan.

User dapat membuat pemesanan ruang rapat dan membatalkan pemesanan miliknya
sendiri. User tidak dapat mengubah atau menghapus pemesanan, mengirim
notifikasi, atau mengelola data pekerja dan akun lain.

### Login Tracking Perizinan GRC

Halaman GRC memakai Supabase Auth dan akun yang sama dengan e-MIRA. Akun harus
berstatus aktif dan memiliki centang akses **Tracking Perizinan GRC**. Nama akun
otomatis dipakai sebagai nama pencatat/edit atau "reporter" dan kolom tersebut
dikunci.

- Password tidak disimpan di GRC; verifikasi dilakukan Supabase Auth.
- Akun nonaktif tidak dapat masuk.
- Akun dan password dikelola dari e-MIRA melalui menu **Akun**.
- Perubahan profil, role, status, dan akses disiarkan realtime. Jika akses GRC
  atau e-MIRA dicabut, akun dinonaktifkan, atau akun dihapus, sesi yang sedang
  terbuka langsung logout.
- Login e-MIRA dan GRC memakai sesi Supabase yang sama di browser tersebut.
- Data, checklist, tindak lanjut, dan Log-Update GRC disimpan di Supabase tabel
  `grc_state`. Perubahan user disimpan dulu sebagai draft cloud di `grc_drafts`
  dan baru menjadi data resmi setelah **Submit Perubahan** dikonfirmasi. Jika
  cloud belum berisi data, data lokal lama dijadikan draft saat login pertama,
  lalu salinan lokal dihapus; user perlu menekan Submit untuk menyimpan draft
  pertama. Jika cloud sudah berisi data, data cloud dipakai. Jalankan
  [`supabase/grc-cloud.sql`](supabase/grc-cloud.sql) sebelum login pertama agar
  tabel, draft, backup, dan view cloud tersedia. Jika versi lama
  `grc-cloud.sql` sudah pernah dijalankan, jalankan ulang file terbaru sebelum
  membuka aplikasi versi ini.
- Setiap submit otomatis membuat backup di `grc_backups`. Sistem menyimpan 20
  versi sebelumnya. Super User dapat membuka menu **Backup** dan melakukan
  restore; Log-Update tidak ikut di-rollback dan aksi restore dicatat di log.

Di halaman GRC tersedia tombol **Pengaturan User** untuk Admin dan Super User.
Tombol itu membuka dialog yang terhubung ke **pengaturan user e-MIRA**:

- **Super User** dapat menambah/mengedit akun, mengubah role, mengatur akses
  e-MIRA/GRC, reset password, menonaktifkan akun, serta memakai menu **Backup &
  Restore** data GRC.
- **Admin** dapat menambah akun User dan memilih centang akses saat pembuatan
  melalui e-MIRA; batas pengelolaan akun mengikuti otorisasi Admin di e-MIRA.
- **User** hanya dapat mengubah password sendiri melalui dialog Pengaturan di
  GRC. Jika lupa password, pengguna harus menghubungi Admin.

Saat user mengedit, perubahan masuk ke draft cloud. Di bagian bawah muncul bar
**Submit Perubahan**; user harus membuka konfirmasi, membaca daftar perubahan dan
nama user terakhir, mencentang pernyataan, lalu menekan **YA, GANTI DATA**.
Data cloud terakhir tetap dipakai oleh Preview Dashboard dan user lain sampai
Submit dikonfirmasi. Jika data cloud berubah saat dialog terbuka, konfirmasi
diperbarui otomatis sebelum submit diproses.

Tombol **Preview Dashboard** tersedia di **halaman login GRC**, sehingga status
terakhir dapat dilihat tanpa login. Tampilan hanya berupa ringkasan: progress
keseluruhan, jumlah status, progress fase, status per kelompok izin, dan tabel
progress per izin. Setiap baris menampilkan nomor, nama izin, kelompok, status,
dan persentase progress. Selama preview aktif, halaman login/aplikasi utama
dikunci dan checklist, tindak lanjut, serta tombol pengubahan tidak dapat
diakses. Klik **Tutup Preview** untuk kembali.

Preview tanpa login mengambil ringkasan terbaru dari cloud melalui view
`grc_public_dashboard`; detail internal tidak ikut diekspos.

Tombol **Log-Update** di topbar GRC (di kanan **Reset**) menampilkan seluruh riwayat perubahan data. Log direset langsung oleh Admin/Super User melalui cloud. Setiap
entri ditampilkan berurutan: nama pengguna, waktu perubahan (WIB), lalu rincian
perubahan yang dilakukan. Log disimpan di `S.log` dan tidak dipotong jumlah
entrinya, sehingga semua perubahan ikut tersimpan, diekspor, dan digabung saat
impor. Nama pencatat diambil dari akun yang login; field nama manual di topbar
telah dihapus. Untuk mengosongkan log, buka **Log-Update** lalu tekan **Reset Log**
(hanya Admin/Super User) dan konfirmasi.

### Update versi aplikasi

e-MIRA dan GRC memeriksa `version.json` secara berkala dan saat tab difokuskan.
Jika deployment baru terdeteksi, halaman dimuat ulang otomatis sehingga user
tidak perlu refresh atau membersihkan cache setelah versi pertama yang memuat
pemeriksaan ini. Reload ditunda saat ada draft yang belum disubmit atau dialog
terbuka. Tab lama yang belum memuat pemeriksaan tersebut tetap perlu satu kali
reload. Detail build command ada di
[DEPLOY-CLOUDFLARE.md](DEPLOY-CLOUDFLARE.md).

### Auto logout

e-MIRA dan Tracking Perizinan GRC keluar otomatis setelah **30 menit tanpa
aktivitas** (default). Peringatan muncul **60 detik** sebelum sesi berakhir,
dengan pilihan **Tetap Masuk** atau **Keluar Sekarang**.

Pengaturan yang sama dipakai oleh kedua aplikasi. GRC membaca pengaturan dari
`app_state` saat login dan mengikuti perubahan pengaturan e-MIRA yang tersimpan
di browser. GRC memakai kunci aktivitas sesi yang sama dengan e-MIRA, sehingga
aktivitas di salah satu aplikasi memperpanjang sesi dan logout/idle di salah
satu aplikasi mengakhiri sesi yang sama.

Super User dapat mengubahnya melalui:

```text
Pusat Data → Auto logout → Atur
```

Pilihan batas waktu: 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, atau 240 menit.
Pilihan peringatan: 15, 30, 60, 90, atau 120 detik. Peringatan harus lebih pendek
daripada batas waktu logout.

- Pengaturan disimpan di `app_state` sehingga berlaku untuk semua perangkat, e-MIRA, dan GRC.
- Jika cloud tidak tersedia, pengaturan disimpan di cache lokal perangkat.
- Aktivitas mouse, keyboard, scroll, dan sentuhan memperpanjang sesi.
- Waktu aktivitas terakhir disimpan di browser, sehingga membuka kembali tab
  setelah melewati batas akan meminta login ulang.
- Membuka beberapa tab tetap tersinkron: logout di satu tab juga mengakhiri sesi
  di tab lain.

Auto logout ini **tidak mencegah Supabase Free mempause project** setelah
sekitar 7 hari tanpa aktivitas database. Resume project tetap dilakukan dari
Dashboard Supabase.

## Pratinjau

![Pratinjau PROJIC](docs/preview-desktop.jpg)

## Menjalankan secara lokal

Buka `index.html` langsung di browser, atau jalankan server lokal:

```bash
cd WebSite_ProjectRnP
python3 -m http.server 8080
```

Lalu buka `http://localhost:8080`.

> Login e-MIRA, data cloud, dan informasi cuaca memerlukan koneksi internet.
> Gunakan server HTTP/HTTPS (bukan `file://`) agar autentikasi Supabase bekerja
> dengan baik.

## Struktur repositori

```text
.
├── index.html
├── README.md
├── netlify.toml
├── robots.txt
├── .gitignore
├── .nojekyll
├── apps/
│   ├── README.md
│   ├── e-mira/
│   │   ├── index.html        # e-MIRA
│   │   └── supabase-config.js # URL + publishable key Supabase
│   └── tracking-perizinan-grc/
│       └── index.html        # Tracking Perizinan GRC — satu berkas mandiri
├── supabase/
│   ├── setup.sql             # skema, RLS, trigger, invite
│   ├── grants.sql            # grant untuk role authenticated
│   └── README.md             # panduan setup Supabase
├── docs/
│   ├── preview-desktop.jpg
│   └── preview-full.jpg
└── assets/
    ├── css/styles.css
    ├── fonts/
    │   ├── ibm-plex-sans-latin.woff2
    │   └── ibm-plex-serif-italic-latin.woff2
    ├── images/
    │   ├── cilacap-refinery.jpg
    │   └── favicon.svg
    ├── js/
    │   ├── apps.js          # daftar aplikasi
    │   └── main.js          # render direktori, jam, cuaca, dialog
    ├── vendor/
    │   └── supabase.js      # pustaka Supabase JS (vendored)
    └── logos/
        ├── pertamina.svg
        ├── danantara-main.png
        ├── danantara-mark.png
        └── danantara-reverse.png
```

## Lokasi aplikasi

Semua aplikasi HTML disimpan di folder **`apps/`**. Setiap aplikasi memiliki
foldernya sendiri agar seluruh asetnya tetap menyatu.

- Aplikasi satu berkas: misalnya
  `apps/nama-aplikasi/index.html`.
- Aplikasi dengan CSS/JS/gambar: simpan **semua aset di dalam folder
  aplikasinya**, bukan di folder `assets/` milik portal.
- Gunakan path relatif di dalam aplikasi, misalnya `style.css` atau
  `gambar/logo.png`.
- Panduan singkat ada di [apps/README.md](apps/README.md).

## Mendaftarkan aplikasi

Tambahkan satu entri pada **`assets/js/apps.js`**:

```js
{
  id: "nama-aplikasi",
  name: "Nama Aplikasi",
  subtitle: "Keterangan singkat",
  description: "Deskripsi yang tampil pada kartu aplikasi.",
  category: "Project",
  icon: "grid",
  href: "apps/nama-aplikasi/index.html",
  tags: ["Fitur 1", "Fitur 2"],
  note: "Akses internal"
}
```

Jumlah aplikasi pada hero dan direktori akan menyesuaikan otomatis. Bila hanya
ada satu aplikasi, portal menampilkan kartu besar; bila dua atau lebih, semua
aplikasi tampil sebagai kartu direktori yang setara.

Ikon yang tersedia: `meeting`, `grid`, `chart`, `folder`, `shield`, `tools`.
Tautan `http://` atau `https://` dibuka di tab baru.

## Cuaca BMKG

Kartu cuaca memuat prakiraan terdekat, kelembapan, angin, curah hujan, serta
prakiraan **Hari ini, Besok, dan Lusa**. Sumber data:

```text
https://api.bmkg.go.id/publik/prakiraan-cuaca?adm4=33.01.22.1001&x=1
```

API publik BMKG tersebut gratis dan tidak memerlukan API key. Data disimpan
sementara di `localStorage` selama 30 menit. Tautan **Lihat BMKG** menuju
prakiraan resmi BMKG untuk Cilacap.

Lokasi dapat diubah melalui `WEATHER_URL` di `assets/js/main.js`. Tautan BMKG
berada pada elemen `.wx-link` di `index.html`.

## Navigasi aplikasi

- **e-MIRA** menampilkan menu **PROJIC** di sidebar setelah pengguna masuk.
- **Tracking Perizinan GRC** menampilkan tautan **Kembali ke portal PROJIC** di
  halaman login. Setelah login, navigasi utama ada di topbar melalui tombol
  **Pengaturan** dan **Log-Update**.

## Tipografi dan tampilan

- **IBM Plex Sans** untuk antarmuka dan judul.
- **IBM Plex Serif Italic** untuk aksen judul.
- Font disematkan sebagai data URI agar tetap tampil saat halaman dibuka
  langsung dari `file://`.
- Jam live WIB ditampilkan besar pada kartu cuaca dan tetap tersedia pada
  header.

## Publikasi ke Cloudflare Pages

Cloudflare Pages cocok untuk situs statis ini dan memiliki bandwidth/request
yang tidak dibatasi pada pemakaian normal. Panduan lengkap ada di
[DEPLOY-CLOUDFLARE.md](DEPLOY-CLOUDFLARE.md).

## Publikasi ke Netlify

Repositori ini sudah menyertakan `netlify.toml` di root dengan konfigurasi situs
statis:

```toml
[build]
  publish = "."

[[redirects]]
  from = "/*"
  to = "/index.html"
  status = 200
```

Di Netlify, buka **Site configuration → Build & deploy → Build settings**, lalu
pastikan:

| Pengaturan | Nilai |
|---|---|
| Base directory | kosong (jika `index.html` ada di root repo) |
| Build command | kosong |
| Publish directory | `.` |
| Production branch | branch utama repo, misalnya `main` |

Jika seluruh isi proyek berada di subfolder repo (misalnya
`WebSite_ProjectRnP/`), isi **Base directory** dengan nama folder tersebut dan
publish directory tetap `.`.

### Jika Deploy Preview tampil tetapi URL live “Page Not Found”

1. Buka **Deploys** dan pastikan deploy terbaru berstatus **Published** pada
   konteks **Production**, bukan hanya **Deploy Preview**.
2. Cocokkan **Production branch** di Netlify dengan branch utama GitHub
   (`main` atau `master`).
3. Pastikan `index.html` berada di root repo, bukan di dalam folder tambahan.
4. Pastikan **Publish directory** mengarah ke folder yang berisi `index.html`.
5. Setelah mengubah build settings, jalankan **Trigger deploy → Deploy site**.

## Publikasi ke GitHub Pages

1. Buat repositori baru di GitHub, lalu dari folder proyek jalankan:

   ```bash
   git init
   git add .
   git commit -m "Initial PROJIC portal"
   git branch -M main
   git remote add origin https://github.com/USERNAME/NAMA-REPO.git
   git push -u origin main
   ```

2. Di GitHub, buka **Settings → Pages**.
3. Pilih **Deploy from a branch**, branch `main`, folder **/(root)**.
4. Simpan. Situs akan tersedia di
   `https://USERNAME.github.io/NAMA-REPO/`.

`.nojekyll` sudah disertakan agar GitHub Pages menyajikan seluruh berkas statis
tanpa pemrosesan Jekyll. Semua tautan aplikasi menggunakan path relatif sehingga
tetap berfungsi pada URL project page GitHub.

> **Catatan keamanan:** portal dan aplikasi berisi informasi internal. Gunakan
> repositori privat atau kontrol akses organisasi. `robots.txt` dan meta
> `noindex` hanya mengurangi indeks mesin pencari, bukan pengganti autentikasi.

## Sumber data dan aset

- Data cuaca: [JSON prakiraan BMKG](https://www.bmkg.go.id/publik/cuaca/33.01.22.1001?x=1) (gratis).
- Prakiraan resmi: [BMKG — Prakiraan Cuaca Cilacap](https://www.bmkg.go.id/cuaca/prakiraan-cuaca/33.01.22.1001).
- Logo Pertamina: [Wikimedia Commons — Pertamina Logo.svg](https://commons.wikimedia.org/wiki/File:Pertamina_Logo.svg).
- Logo Danantara Indonesia: [Media Center / Asset BPI Danantara](https://www.danantarindonesia.co.id/id/media-center/asset).
- Foto Kilang Pertamina Cilacap: [Wikimedia Commons — Kilang Pertamina Cilacap.jpg](https://commons.wikimedia.org/wiki/File:Kilang_Pertamina_Cilacap.jpg),
  sumber Pemerintah Kabupaten Cilacap (domain publik).
- Font: IBM Plex Sans dan IBM Plex Serif (Google Fonts, SIL Open Font License).

Logo merupakan merek dagang pemiliknya masing-masing dan digunakan untuk
keperluan internal portal ini. Pastikan penggunaan sesuai pedoman brand
Pertamina dan Danantara Indonesia.
