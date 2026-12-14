# Rencana Pembayaran QRIS PourPay

## Status

Pembayaran yang dipilih adalah **Midtrans Core API QRIS Sandbox**. Kerangka
implementasi client/backend tersedia, termasuk pembuatan QR, pemeriksaan
status, pembatalan, webhook, verifikasi signature, dan rekonsiliasi lokal.
Belum ada kredensial atau merchant Sandbox yang dikonfigurasi, sehingga belum
ada transaksi end-to-end nyata yang diverifikasi.

Xendit yang ditampilkan sebagai opsi di file simulasi tidak diimplementasikan;
untuk tahap ini hanya Midtrans Sandbox yang digunakan. Jangan memakai contoh
key atau data yang tertanam di file simulasi sebagai kredensial nyata.

## Alur transaksi

1. Kasir memilih QRIS. Pilihan hanya tersedia jika backend diaktifkan dan
   pengguna sudah login; transaksi tunai tetap bisa dipakai saat offline.
2. Flutter mengirim detail transaksi dan UUID operasi ke
   `POST /api/v1/payments/qris`.
3. Vercel memvalidasi sesi/role dan transaksi, menyimpan record transaksi serta
   pembayaran secara idempoten, kemudian membuat charge QRIS ke Midtrans
   Sandbox. Server key hanya berada pada environment server.
4. Flutter menampilkan gambar QR dari endpoint PourPay dan memeriksa status
   backend setiap tiga detik. Kasir dapat meminta pemeriksaan ulang atau
   membatalkan pembayaran.
5. Midtrans mengirim notifikasi ke `/api/v1/webhooks/midtrans`. Backend
   memverifikasi signature SHA-512, lalu mengambil status langsung dari Midtrans
   dan memeriksa invoice serta nominal sebelum memperbarui database.
6. Flutter hanya menandai transaksi lunas setelah endpoint status PourPay
   mengembalikan `paid`. QRIS pending tidak masuk perhitungan omzet.
7. Jika browser terputus/ditutup, record QRIS lokal menyimpan ID pembayaran;
   setelah login dan sinkronisasi berikutnya, status direkonsiliasi dari server.

## Status pembayaran

Status yang digunakan: `pending`, `paid`, `expired`, `failed`, dan `cancelled`.
Status pembayaran disimpan terpisah dari status sinkronisasi transaksi. Respons
UI atau klik kasir tidak dapat menjadi bukti pembayaran.

## Keamanan dan operasional

- Midtrans harus tetap disetel ke Sandbox (`MIDTRANS_ENV=sandbox`); implementasi
  server menolak konfigurasi selain Sandbox.
- Simpan `MIDTRANS_SERVER_KEY` hanya di environment Vercel. Jangan menaruh key
  di Flutter, repository, URL, log, atau screenshot.
- Atur notification URL Sandbox menjadi
  `https://<domain>/api/v1/webhooks/midtrans`.
- Polling membaca status tersimpan server; webhook diverifikasi dan status
  dikonfirmasi melalui Midtrans sebelum database berubah.
- Gunakan idempotency UUID yang sama untuk retry agar invoice/pembayaran tidak
  dibuat berulang.
- Batalkan atau biarkan kedaluwarsa pembayaran yang tidak selesai; jangan
  hapus transaksi lokal yang belum direkonsiliasi.
- Jangan aktifkan pembayaran live tanpa proses cutover, rekonsiliasi, dan
  persetujuan merchant yang terpisah.

## Validasi sebelum pemakaian

1. Terapkan Supabase migration pada project staging dan siapkan akun owner.
2. Isi Vercel Preview dengan Supabase credentials dan key Sandbox.
3. Uji satu pembayaran sukses dan pastikan transaksi baru dihitung sebagai
   omzet setelah status `paid`.
4. Uji pembayaran expired, failed, cancelled, webhook duplikat, signature
   salah, jumlah tidak cocok, retry, serta refresh/penutupan browser saat
   status pending.
5. Pastikan kasir tanpa koneksi tidak bisa membuat QRIS dan tetap dapat
   menyelesaikan penjualan tunai.
6. Cocokkan transaksi, nominal, invoice, dan status pada dashboard Midtrans
   Sandbox dengan database dan riwayat PourPay.
7. Setelah deploy, pantau error gateway tanpa mencatat data pelanggan atau
   kredensial.

## Hal yang masih perlu dibahas

- Kredensial, akun merchant, dan notifikasi Sandbox harus disediakan/diatur
  pada dashboard Vercel dan Midtrans sebelum tes nyata.
- Domain Vercel final perlu dimasukkan ke konfigurasi notifikasi Midtrans.
- Aturan pengembalian dana/refund, rekonsiliasi operasional, dan waktu cutover
  ke production belum disepakati.
- Kebijakan retensi backup berlaku untuk snapshot transaksi yang berisi nama
  dan umur pelanggan; tetapkan sebelum menyimpan data produksi.
