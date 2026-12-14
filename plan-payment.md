# Rencana Pembayaran QRIS PourPay (Dibatalkan)

> **Dibatalkan:** Integrasi Vercel dan Midtrans tidak lagi digunakan. Checkout
> saat ini hanya mendukung tunai lokal. Dokumen ini disimpan sebagai catatan
> historis dan bukan instruksi implementasi aktif.

## Status saat dibatalkan

Rencana sebelumnya memilih **Midtrans Core API QRIS Sandbox**; Xendit tidak
diimplementasikan. Kode integrasi yang pernah dibuat telah dihapus. Tidak ada
kredensial merchant atau project cloud yang dikonfigurasi, dan transaksi
Sandbox nyata tidak pernah diuji.

## Alur pembayaran lama (kode telah dihapus)

1. QRIS tersedia hanya ketika backend diaktifkan dan pengguna telah login.
   Penjualan tunai tetap bisa dilakukan offline.
2. Flutter mengirim transaksi dengan UUID idempotensi ke
   `POST /api/v1/payments/qris`.
3. Vercel memvalidasi sesi, role, dan detail transaksi; menyimpan transaksi
   serta pembayaran; lalu meminta charge QRIS ke Midtrans Sandbox.
4. Flutter menampilkan gambar QR dari endpoint PourPay, memeriksa status setiap
   tiga detik, dan menyediakan aksi periksa status/batalkan.
5. Midtrans mengirim notifikasi ke `POST /api/v1/webhooks/midtrans`. Backend
   memeriksa signature SHA-512, mengambil status langsung dari Midtrans, lalu
   mencocokkan invoice dan nominal sebelum memperbarui database.
6. Flutter hanya mencatat pembayaran lunas ketika endpoint status PourPay
   mengembalikan `paid`. Status pending tidak masuk omzet.
7. ID pembayaran disimpan lokal untuk direkonsiliasi setelah koneksi pulih.

Status yang digunakan: `pending`, `paid`, `expired`, `failed`, dan `cancelled`.
Klik kasir atau respons pembuatan QR bukan bukti pembayaran.

## Keamanan pada rencana lama

- Server menolak konfigurasi selain `MIDTRANS_ENV=sandbox`.
- Simpan `MIDTRANS_SERVER_KEY` hanya di environment Vercel. Jangan commit,
  menaruhnya di Flutter, atau membagikannya melalui chat.
- Gunakan URL notifikasi Sandbox:
  `https://<domain>/api/v1/webhooks/midtrans`.
- Retry memakai UUID idempotensi; webhook duplikat tidak boleh menggandakan
  transaksi.
- Jangan aktifkan pembayaran live tanpa pengujian, rekonsiliasi, dan persetujuan
  cutover yang terpisah.

## Pengujian yang direncanakan (belum dilakukan)

1. Terapkan migration Supabase dan siapkan akun owner di project Preview.
2. Atur kredensial Sandbox dan webhook URL pada dashboard provider.
3. Uji transaksi sukses dan pastikan status `paid` baru dihitung sebagai omzet.
4. Uji expired, failed, cancelled, webhook duplikat, signature salah, nominal
   tidak cocok, retry, serta browser ditutup ketika pembayaran masih pending.
5. Pastikan tanpa koneksi QRIS tidak dapat dibuat dan pembayaran tunai tetap
   dapat diselesaikan.
6. Cocokkan invoice, nominal, dan status pada dashboard Midtrans Sandbox dengan
   database dan riwayat PourPay.

## Hal yang belum disiapkan

- Kredensial merchant Sandbox dan konfigurasi notification URL.
- Domain Vercel Preview/Production.
- Proses refund/rekonsiliasi operasional sebelum cutover live.
- Kebijakan backup untuk snapshot transaksi yang berisi nama dan umur
  pelanggan.
