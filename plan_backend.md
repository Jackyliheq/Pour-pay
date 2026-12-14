# Rencana Backend PourPay

## Status Implementasi

Fondasi backend telah ditambahkan ke repository, tetapi belum diprovisikan atau
dideploy. Tidak ada project Supabase/Vercel atau kredensial Sandbox yang
tersedia di lingkungan kerja ini. Karena itu login cloud, sinkronisasi nyata,
webhook Midtrans, backup, dan deployment belum bisa diuji end-to-end.

| Area | Status |
| --- | --- |
| Vercel TypeScript Functions | Route dan validasi dasar tersedia |
| Supabase Auth/PostgreSQL | Cookie session dan migration SQL tersedia |
| Cashier accounts | Route owner-only untuk membuat akun dan profil kasir tersedia |
| Produk | Outbox lokal, push/pull, soft delete, dan unggah menu manual tersedia |
| Penjualan tunai | Outbox lokal idempoten dan pull riwayat server tersedia |
| Midtrans QRIS | Sandbox-only; QR, polling, cancel, webhook, dan verifikasi server tersedia; belum dicoba dengan merchant |
| Retensi nama/umur pelanggan | Pembersihan lokal dan scheduled function tersedia; backup belum dikonfigurasi |
| Impor data lama | Belum tersedia; origin Chrome yang berisi database resmi belum dikonfirmasi |
| Gambar produk khusus | Upload Storage belum tersedia; referensi asset bawaan dapat disinkronkan |
| Deployment dan operasional | Belum dilakukan |

QRIS hanya aktif jika aplikasi dibangun dengan backend diaktifkan dan pengguna
masuk. Penjualan tunai tetap bisa disimpan lokal saat offline. Database browser
tetap terikat pada origin (scheme, host, port); perubahan origin tidak memindah
IndexedDB secara otomatis.

## Tujuan dan keputusan yang disepakati

- Satu outlet.
- Vercel untuk Flutter Web dan TypeScript Functions.
- Supabase untuk PostgreSQL dan Auth; Midtrans Core API QRIS Sandbox untuk
  pembayaran. Storage bucket privat telah didefinisikan, tetapi upload gambar
  belum diimplementasikan.
- Akun individual owner dan kasir; role diperiksa di server. Pemilih profil
  shift lokal di kanan atas tetap digunakan untuk atribusi, bukan pengganti
  identitas akun.
- SQLite Web/IndexedDB untuk data lokal. Penjualan tunai bisa offline dan
  disinkronkan kemudian; QRIS memerlukan koneksi.
- Data pelanggan yang boleh dicatat hanya nama dan umur dalam tahun penuh,
  opsional; bukan tanggal lahir. Nama dan umur dihapus setelah 365 hari, tanpa
  menghapus nilai penjualan atau item.
- Midtrans tetap Sandbox sampai cutover live disetujui terpisah.

## Arsitektur

```text
Flutter Web
  ├─ SQLite Web / IndexedDB + outbox
  └─ HTTPS /api/v1/* → Vercel Functions
       ├─ Supabase Auth (cookie session)
       ├─ Supabase PostgreSQL (akses server-only)
       └─ Midtrans Sandbox Core API ← webhook terverifikasi
```

Flutter tidak menerima Supabase service-role key atau Midtrans Server Key.
Function memvalidasi sesi, role, dan input sebelum mengakses database. Tabel
Supabase mengaktifkan RLS dan tidak memberikan akses tabel langsung ke role
`anon`/`authenticated`; operasi database backend menggunakan service role.

## Endpoint yang tersedia

| Endpoint | Fungsi |
| --- | --- |
| `POST /api/v1/auth/login` | Login email/password dan set cookie session |
| `POST /api/v1/auth/refresh` | Refresh cookie session |
| `GET /api/v1/auth/me` | Memeriksa sesi dan role |
| `POST /api/v1/auth/logout` | Mengakhiri sesi |
| `GET /api/v1/products` | Mengambil menu cloud |
| `POST /api/v1/products` | Owner menyimpan menu dengan UUID idempoten |
| `GET /api/v1/transactions` | Mengambil transaksi; maksimum 500 hasil per permintaan |
| `POST /api/v1/transactions` | Membuat transaksi tunai idempoten |
| `POST /api/v1/payments/qris` | Membuat transaksi dan QR Midtrans Sandbox |
| `GET /api/v1/payments/{id}` | Membaca status pembayaran otoritatif |
| `GET /api/v1/payments/qr?id={id}` | Mengambil gambar QR melalui backend |
| `POST /api/v1/payments/cancel?id={id}` | Membatalkan pembayaran jika didukung provider |
| `POST /api/v1/webhooks/midtrans` | Memverifikasi notifikasi dan status Midtrans |
| `POST /api/v1/admin/cashiers` | Owner membuat akun Auth dan profil kasir |
| `GET /api/v1/health` | Pemeriksaan fungsi |
| `GET /api/v1/cron/retention` | Job terjadwal; memerlukan `CRON_SECRET` |

Job cron harian membersihkan nama/umur pelanggan yang melewati 365 hari pada
database aktif. Aplikasi juga melakukan pembersihan lokal saat membuka database.
Kebijakan salinan backup tetap harus dikonfigurasi dan disepakati.

## Cara deploy yang direncanakan

1. Buat project Supabase dan terapkan
   `supabase/migrations/202612140001_initial_schema.sql`.
2. Buat user owner di Supabase Auth dan tambahkan UUID-nya ke
   `public.user_profiles` dengan role `owner`.
3. Hubungkan repository ke Vercel. Build menjalankan `npm run build`, yang
   melakukan TypeScript check dan Flutter Web release build. Jika Flutter belum
   terpasang, helper Linux mengunduh Flutter 3.47.5.
4. Isi environment variables di Vercel, bukan di repository:
   `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`,
   `MIDTRANS_SERVER_KEY`, `MIDTRANS_ENV=sandbox`, `CRON_SECRET`,
   `FLUTTER_BACKEND_ENABLED=true`; `FLUTTER_API_BASE_URL` dikosongkan untuk
   same-origin.
5. Atur notification URL Midtrans Sandbox menjadi
   `https://<domain>/api/v1/webhooks/midtrans`.
6. Deploy Preview dan verifikasi login, otorisasi role, cash sync, menu sync,
   pembayaran QRIS, webhook, serta job retensi sebelum mengaktifkan domain
   Production.

Owner dapat membuat akun kasir melalui route provisioning; jangan membuat akun
atau membagikan password melalui source control. Atur proses reset password,
verifikasi email, dan kredensial awal sebelum dipakai karyawan.

## Batasan dan risiko yang tersisa

- Sinkronisasi transaksi mengunduh paling banyak 500 hasil terbaru per run;
  belum ada pagination atau impor historis.
- Data transaksi lama, profil kasir lama, dan menu dari origin Chrome lama
  belum dipindahkan. Jangan menghapus database browser sumber sebelum jumlah
  dan sampel hasil impor diverifikasi.
- Upload file gambar produk khusus ke Supabase Storage belum ada.
- Konflik ketika dua sesi owner menyunting menu belum memiliki version check;
  hindari perubahan bersamaan sampai kebijakannya ditetapkan.
- Pembaruan pelanggan di database aktif tidak otomatis menghapus snapshot dalam
  backup yang sudah dibuat. Tentukan masa retensi backup sebelum data nyata
  dipakai.
- Reset password pengguna dan forced password change belum tersedia di UI.
- Belum ada audit/security review menyeluruh, verifikasi restore backup,
  uji beban, atau pengujian dengan project/provider nyata.
- Region Supabase/Vercel, domain, dan target RPO/RTO belum ditetapkan.

## Hal yang masih perlu keputusan

1. **Origin impor:** URL lengkap (termasuk port) Chrome yang menyimpan produk,
   kasir, transaksi, dan item resmi. Origin lain memiliki IndexedDB berbeda.
2. **Backup:** berapa lama backup dipertahankan dan bagaimana kebijakan 365 hari
   untuk data pelanggan berlaku pada backup/arsip.
3. **Konflik menu:** siapa yang boleh mengubah produk/harga dan bagaimana
   perubahan bersamaan diselesaikan.
4. **Operasional:** domain dan region, pengelola Supabase/Vercel, serta target
   pemulihan RPO/RTO dan anggaran.
5. **Gambar khusus:** apakah diperlukan pada tahap awal dan bagaimana impor
   file lama disetujui.
6. **Akun:** metode reset password dan alur pemberian kredensial awal ke kasir.
7. **Pembayaran live:** cutover Midtrans production hanya setelah sandbox,
   rekonsiliasi, refund, dan akses merchant disetujui.

## Kriteria rilis

- Kasir dapat login dengan role yang tepat; akun cashier tidak dapat mengubah
  menu atau mengakses transaksi kasir lain.
- Penjualan tunai offline tetap tersimpan dan retry tidak membuat invoice
  duplikat.
- Menu server dan menu lokal dapat direkonsiliasi tanpa menghapus item historis.
- QRIS hanya dinyatakan lunas setelah status server memverifikasi Midtrans.
- Kegagalan sinkronisasi menampilkan status yang jelas dan tidak menghapus data
  lokal.
- Retensi 365 hari dan backup/restore diuji pada staging.
- Produk, kasir, transaksi, dan item lama sudah diimpor dan diverifikasi sebelum
  local-only data dianggap aman dipindahkan.
