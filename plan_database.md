# Rencana Database PourPay

> **Dibatalkan:** Database aktif sekarang hanya SQLite/IndexedDB lokal. Skema
> Supabase dan sinkronisasi cloud yang dibahas di dokumen ini tidak ada lagi
> dalam implementasi. Dokumen ini disimpan sebagai catatan historis.

## Status saat dibatalkan

Pada saat rencana cloud dibatalkan, PourPay memiliki dua lapisan penyimpanan:

1. **SQLite lokal versi 6** untuk menu, transaksi, kasir lokal, pengaturan, dan
   operasi offline. Pada web, SQLite menggunakan IndexedDB dan terikat pada
   origin browser.
2. Skema PostgreSQL Supabase pernah disiapkan, tetapi tidak pernah diterapkan;
   seluruh migration dan kode terkait sudah dihapus.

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

Skema SQLite versi 6 masih memiliki beberapa kolom dan tabel legacy untuk
menjaga kompatibilitas data yang sudah tersimpan. Aplikasi lokal tidak lagi
membuat antrean sync atau memproses pembayaran QRIS. Produk yang sudah digunakan
transaksi diarsipkan, bukan dihapus.

### Skema Supabase lama (migration telah dihapus)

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

Tidak ada tabel profil pelanggan lintas transaksi. Nama dan umur pelanggan
disimpan pada snapshot transaksi dan dihapus secara lokal sesuai masa retensi.

## Aturan integritas dan privasi

- Satu outlet; schema saat ini tidak memuat `outlet_id`/`business_id`.
- Nama pelanggan opsional, maksimum 100 karakter. Umur opsional adalah integer
  1–120 tahun dan hanya boleh diisi jika nama tersedia.
- Nomor meja terpisah dari data pelanggan, sehingga retensi tidak menghapusnya.
- Bersihkan nama dan umur saat transaksi lebih tua dari 365 hari. Pertahankan
  invoice, nominal, metode pembayaran, item, dan atribusi kasir.
- Retensi dijalankan saat database lokal dibuka. Tidak ada database server atau
  job retensi cloud aktif.
- Harga, total, uang tunai, subtotal, dan jumlah disimpan sebagai integer;
  validasi memastikan jumlah item konsisten dengan total.
- Produk yang sudah dipakai transaksi memakai soft delete. Item transaksi
  menyimpan snapshot nama dan harga agar struk historis tidak berubah.
- UUID lokal membantu mempertahankan identitas data yang sudah tersimpan.
- Jangan menyimpan password mentah, nomor kartu, CVV, atau secret gateway di
  database aplikasi.

## Sinkronisasi cloud lama (kode telah dihapus; catatan historis)

Implementasi lama sempat membuat outbox lokal, push/pull produk dan transaksi,
serta integrasi QRIS. Kode sinkronisasi dan gateway sudah dihapus; tidak ada
operasi cloud yang berjalan.

## Migrasi SQLite

Versi database saat ini adalah **6**. Migrasi bertahap mempertahankan database
yang sudah ada dan mencakup profil kasir, umur pelanggan, arsip menu, nomor
meja, serta kolom legacy yang pernah digunakan oleh integrasi cloud. Kode saat
ini tidak menulis atau membaca antrean sync. Database lama tidak dihapus atau
diturunkan versinya, agar transaksi dan profil kasir yang tersimpan tetap aman.

Sebelum rilis, pengujian migration harus mencakup database versi lama yang berisi
transaksi/item, bukan hanya database kosong. Jangan menghapus atau mengganti
database browser sumber sebelum backup dan perbandingan jumlah data diverifikasi.

## Rencana impor cloud lama (dibatalkan)

Rencana sebelumnya adalah mengimpor produk, profil kasir, transaksi, dan item
dari Chrome. Proses impor tidak dibuat dan tidak lagi menjadi kebutuhan karena
integrasi cloud dibatalkan.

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

## Keputusan rencana cloud yang belum pernah dijalankan

- Origin, backup cloud, sinkronisasi lintas perangkat, dan deployment tidak
  dikonfigurasi.

## Kriteria rilis cloud lama (dibatalkan)

- Migration dan rollback/pemulihan diuji pada salinan staging yang berisi data.
- Data sumber Chrome sudah diimpor dan jumlah transaksi/item diverifikasi.
- Retry tidak membuat transaksi atau produk duplikat; transaksi offline tetap
  bertahan setelah restart browser.
- QRIS pending/paid/expired/cancelled direkonsiliasi tanpa menaikkan omzet
  sebelum status paid.
- Pembersihan 365 hari diuji pada lokal dan server, termasuk kebijakan backup.
- Backup dapat dipulihkan dan data pelanggan yang melewati retensi tidak
  tertinggal pada database aktif.
