# Rencana Database PourPay

## Status

PourPay sekarang memiliki dua lapisan penyimpanan:

1. **SQLite lokal versi 6** untuk menu, transaksi, kasir lokal, pengaturan, dan
   operasi offline. Pada web, SQLite menggunakan IndexedDB dan terikat pada
   origin browser.
2. **Skema PostgreSQL Supabase** telah ditulis dalam migration SQL sebagai
   fondasi cloud, tetapi migration belum diterapkan ke project Supabase nyata.
   Belum ada data lama yang diimpor atau sinkronisasi cloud yang diuji
   end-to-end.

Database aplikasi bukan tabel pelanggan terpisah. Data pelanggan hanya nama dan
umur dalam tahun penuh (opsional) yang melekat pada transaksi. Tidak ada
tanggal lahir, nomor telepon, atau email pelanggan.

## Data yang disimpan

### SQLite lokal

| Tabel | Fungsi |
| --- | --- |
| `products` | Menu, harga, ketersediaan, UUID stabil, dan soft-delete |
| `transactions` | Invoice, metode/status pembayaran, nama dan umur pelanggan opsional, nomor meja, kasir, serta status sync |
| `transaction_items` | Snapshot nama produk, varian, harga, jumlah, dan subtotal saat penjualan |
| `cashiers` | Profil shift lokal; profil aktif disimpan pada pengaturan |
| `app_settings` | Pengaturan lokal dan kasir yang sedang bertugas |
| `sync_outbox` | ID operasi tunai yang menunggu sinkronisasi; tidak menyimpan salinan payload pelanggan |
| `product_sync_outbox` | Produk lokal yang menunggu push ke server |

UUID client memisahkan identitas lintas perangkat dari integer ID SQLite.
Pembayaran QRIS menyimpan ID pembayaran dan status lokal supaya status server
dapat direkonsiliasi setelah koneksi pulih. Produk yang sudah digunakan
transaksi diarsipkan, bukan dihapus.

### Supabase PostgreSQL

Migration
`supabase/migrations/202612140001_initial_schema.sql` mendefinisikan:

| Tabel | Fungsi utama |
| --- | --- |
| `user_profiles` | Role owner/cashier yang terhubung ke Supabase Auth |
| `cashiers` | Profil kasir server dan hubungan akun Auth |
| `products` | Menu server, UUID client, asset metadata, dan soft delete |
| `transactions` | Penjualan, UUID idempoten, snapshot pelanggan/kasir, serta status bayar |
| `transaction_items` | Snapshot item penjualan |
| `payments` | Referensi Midtrans, nominal, QR, dan status otoritatif |
| `sync_operations` | Kunci idempotensi untuk retry operasi |
| `audit_events` | Jejak kejadian penting tanpa payload pelanggan |

Migration juga menyiapkan bucket privat `product-images`; upload file gambar
dan integrasi bucket belum diterapkan.

Tidak ada tabel profil pelanggan lintas transaksi. `cashier_name_snapshot`
mempertahankan label kasir yang bertugas pada penjualan meskipun profil
berubah. `created_by` menyimpan identitas akun operator.

## Aturan integritas dan privasi

- Satu outlet; schema saat ini tidak memuat `outlet_id`/`business_id`.
- Nama pelanggan opsional, maksimum 100 karakter. Umur opsional adalah integer
  1–120 tahun dan hanya boleh diisi jika nama tersedia.
- Nomor meja terpisah dari data pelanggan, sehingga retensi tidak menghapusnya.
- Bersihkan nama dan umur saat transaksi lebih tua dari 365 hari. Pertahankan
  invoice, nominal, metode pembayaran, item, dan atribusi kasir.
- Retensi dijalankan saat database lokal dibuka dan melalui Vercel Cron untuk
  database server aktif. Kebijakan backup belum diputuskan; salinan backup bisa
  tetap menyimpan data lama sampai kebijakan eksplisit diterapkan.
- Harga, total, uang tunai, subtotal, dan jumlah disimpan sebagai integer;
  validasi memastikan jumlah item konsisten dengan total.
- Produk yang sudah dipakai transaksi memakai soft delete. Item transaksi
  menyimpan snapshot nama dan harga agar struk historis tidak berubah.
- `client_uuid`, invoice, dan operasi sync mencegah duplikasi saat retry.
- Supabase mengaktifkan RLS dan mencabut akses langsung tabel dari
  `anon`/`authenticated`. Function server menggunakan service-role key; key itu
  tidak boleh masuk Flutter atau repository.
- Jangan menyimpan password mentah, nomor kartu, CVV, atau secret gateway di
  database aplikasi.

## Sinkronisasi yang sudah dibangun

- Penjualan tunai tersimpan lokal dan membuat baris `sync_outbox`; retry memakai
  operation UUID yang sama untuk mencegah transaksi ganda.
- Mutasi menu membuat entri `product_sync_outbox`; push/pull menu berjalan
  setelah autentikasi. Tombol owner dapat mengantrekan ulang menu lokal.
- API menarik hingga 500 transaksi terbaru per siklus. Pagination dan impor
  histori penuh belum tersedia.
- Transaksi lokal dengan operasi yang masih pending tidak ditimpa oleh data
  hasil pull. Transaksi remote disimpan secara idempoten berdasarkan UUID
  client.
- QRIS dibuat online melalui backend, dan status hanya dapat berubah melalui
  respons backend/Midtrans; transaksi pending belum dihitung sebagai omzet.
- Menu/server/cloud tidak akan menggantikan database lama otomatis. Perubahan
  port, host, domain, atau skema browser dapat menunjuk ke IndexedDB berbeda.

## Migrasi SQLite

Versi database saat ini adalah **6**. Migrasi bertahap mempertahankan database
yang sudah ada dan mencakup profil kasir, umur pelanggan, arsip menu, nomor
meja, UUID stabil, status pembayaran, outbox tunai, dan outbox produk. Migration
versi 6 membuat tabel outbox produk untuk database versi 5 yang lebih lama.

Sebelum rilis, pengujian migration harus mencakup database versi lama yang berisi
transaksi/item, bukan hanya database kosong. Jangan menghapus atau mengganti
database browser sumber sebelum backup dan perbandingan jumlah data diverifikasi.

## Impor data lama yang masih diperlukan

Disetujui untuk mengimpor produk, profil kasir, transaksi, dan item dari Chrome,
tetapi proses impor belum dibuat. Sebelum menyiapkan migrasi, tentukan origin
lengkap yang benar (scheme, host, dan port); IndexedDB setiap origin terpisah.

Rencana impor:

1. Ekspor/buat salinan SQLite dari origin sumber tanpa menghapusnya.
2. Validasi jumlah produk, profil kasir, transaksi, item, duplikasi invoice,
   nominal, dan transaksi QRIS.
3. Impor dengan UUID/idempotensi dan rekonsiliasi item serta snapshot historis.
4. Bandingkan sampel struk dan total penjualan lokal/server.
5. Pertahankan sumber sampai pengguna mengonfirmasi hasil dan pemulihan diuji.

Belum ada data pelanggan lama atau profil kasir yang dikirim ke Supabase.
Pelanggan tetap tersimpan sebagai snapshot transaksi; tidak ada tabel pelanggan
terpisah untuk dideduplikasi lintas pembelian.

## Keputusan sebelum memakai data nyata

- **Origin Chrome sumber:** diperlukan untuk membaca produk, kasir, dan riwayat
  resmi.
- **Backup:** tentukan masa simpan dan cara menerapkan penghapusan nama/umur
  365 hari pada backup/arsip.
- **Konflik menu:** tentukan aturan saat beberapa owner mengubah menu bersamaan;
  saat ini belum ada kontrol versi/conflict resolution.
- **Gambar khusus:** tentukan apakah harus diimpor; saat ini hanya asset bawaan
  yang dapat disinkronkan.
- **Operasional:** pilih region Supabase/Vercel, domain, dan target pemulihan.

## Kriteria database siap produksi

- Migration dan rollback/pemulihan diuji pada salinan staging yang berisi data.
- Data sumber Chrome sudah diimpor dan jumlah transaksi/item diverifikasi.
- Retry tidak membuat transaksi atau produk duplikat; transaksi offline tetap
  bertahan setelah restart browser.
- QRIS pending/paid/expired/cancelled direkonsiliasi tanpa menaikkan omzet
  sebelum status paid.
- Pembersihan 365 hari diuji pada lokal dan server, termasuk kebijakan backup.
- Backup dapat dipulihkan dan data pelanggan yang melewati retensi tidak
  tertinggal pada database aktif.
