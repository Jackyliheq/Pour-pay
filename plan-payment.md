# Rencana Pembayaran QRIS PourPay

## Tujuan

Mengadaptasi alur pada `pourpay_simulasi_animasi_sandbox_payment_gateway_midtrans_xendit.html`
ke aplikasi Flutter PourPay, dengan pemisahan tegas antara simulasi lokal saat
ini dan integrasi gateway sungguhan di tahap berikutnya.

## Kondisi Saat Ini

- Checkout dan transaksi disimpan lokal menggunakan SQLite.
- Metode QRIS saat ini menampilkan ikon QR placeholder dan meminta kasir
  mengonfirmasi pembayaran secara manual.
- Aplikasi belum memiliki backend, endpoint pembayaran, webhook, atau kredensial
  Midtrans/Xendit.
- HTML adalah visualisasi alur. Contoh QR, payload, signature, dan kredensial di
  dalamnya bukan bukti transaksi atau konfigurasi produksi yang dapat digunakan.

## Tahap 1 — Simulasi Lokal di Aplikasi (implementasi saat ini)

1. Dari checkout, kasir membuka simulasi pembayaran dengan nominal dan nomor
   invoice pesanan yang sedang aktif.
2. Provider yang dipilih untuk tahap awal adalah **Midtrans Sandbox**.
3. UI memperagakan tahapan client → backend → gateway → QR menunggu pembayaran.
4. QR hanya berupa ilustrasi yang jelas ditandai **bukan QR pembayaran**; tidak
   ada payload QRIS palsu yang dapat dipindai.
5. Kasir memilih hasil simulasi sukses atau kedaluwarsa. Sukses meneruskan
   transaksi ke penyimpanan SQLite dan layar struk yang sudah tersedia;
   kedaluwarsa tidak menyimpan transaksi dan menyediakan percobaan ulang.
6. Dialog menampilkan peringatan bahwa ini simulasi lokal tanpa koneksi atau
   verifikasi dari penyedia pembayaran.

**Batasan:** label Midtrans Sandbox hanya menunjukkan target simulasi. Tidak ada
HTTP request ke Midtrans, polling, webhook, settlement, atau pemeriksaan
signature sungguhan.
Transaksi sukses simulasi masih tercatat sebagai transaksi QRIS lokal seperti
alur demo yang ada; jangan gunakan tombol simulasi untuk mengesahkan pembayaran
pelanggan nyata.

## Tahap 2 — Keputusan dan Persiapan Integrasi

Sebelum implementasi gateway nyata, sepakati:

- Konfirmasi bahwa Midtrans tetap menjadi provider pertama untuk integrasi nyata.
- Akun merchant dan kesiapan aktivasi QRIS; gunakan akun sandbox lebih dahulu.
- Backend yang akan dimiliki/dioperasikan, framework, hosting, domain HTTPS,
  penyimpanan transaksi, autentikasi aplikasi, dan kebijakan akses kasir.
- Kontrak endpoint PourPay untuk membuat pembayaran, membaca status, membatalkan
  pembayaran, serta format error dan idempotency key.
- Batas waktu QR, strategi pembaruan status (polling atau push yang aman),
  retry, transaksi terlambat, rekonsiliasi, refund, dan penanganan jaringan
  terputus.
- Apakah transaksi uji perlu dipisahkan dari omzet dan riwayat operasional.
- Kebijakan privasi/retensi untuk data pesanan, invoice, dan identitas pelanggan.

Rahasia server dan token callback hanya boleh berada di secret manager atau
environment backend. Jangan menaruhnya di Flutter, repository, log, atau
dibagikan lewat chat. Jangan memakai contoh credential dari HTML.

## Tahap 3 — Backend dan Adapter Gateway

1. Backend membuat order internal dengan invoice unik dan nominal yang divalidasi
   server dari data pesanan.
2. Backend menghubungi API sandbox provider menggunakan server-side secret,
   menerapkan timeout, idempotency, serta validasi skema response.
3. Backend mengembalikan hanya data yang diperlukan aplikasi, termasuk ID
   referensi, nominal, QR string resmi, dan waktu kedaluwarsa.
4. Endpoint webhook memverifikasi signature/token sesuai dokumentasi resmi
   provider, mencocokkan invoice dan nominal, serta menangani notifikasi duplikat
   secara idempotent.
5. Status server menjadi sumber kebenaran. Redirect aplikasi atau respons
   pembuatan QR tidak dianggap sebagai bukti pembayaran.

Implementasi harus mengikuti dokumentasi resmi provider dan versi API yang
dipilih; jangan menyalin endpoint, contoh response, atau metode verifikasi dari
simulator tanpa verifikasi.

## Tahap 4 — Integrasi Flutter

1. Tambahkan service bertipe untuk membuat QR dan membaca status melalui backend
   PourPay, bukan API provider langsung.
2. Tampilkan QR string resmi dan nominal/invoice dari backend, countdown, status
   pending, error/retry, serta akses membatalkan pembayaran.
3. Poll status dengan batas waktu dan backoff yang wajar jika backend tidak
   menyediakan push; hentikan polling saat dialog ditutup atau status terminal.
4. Simpan transaksi lokal hanya setelah status `PAID` terverifikasi dari backend.
   `EXPIRED`, `FAILED`, `CANCELLED`, dan timeout tidak boleh dianggap lunas.
5. Cegah pembayaran ganda menggunakan invoice/idempotency dan tangani callback
   yang datang setelah kasir menutup dialog.
6. Pertahankan jalur tunai dan pengalaman struk/riwayat yang sudah ada.

## Tahap 5 — Validasi dan Peluncuran

- Uji unit untuk validasi nominal, pemetaan status, idempotency, dan kegagalan
  jaringan.
- Uji integrasi backend dengan sandbox provider, termasuk webhook valid/tidak
  valid, duplikat, expired, dan keterlambatan callback.
- Uji widget untuk loading, QR aktif, sukses, expired, retry, batal, dan error.
- Verifikasi transaksi tidak tersimpan sebagai lunas sebelum status server
  tervalidasi, serta riwayat/omzet dan struk menampilkan data yang benar.
- Uji manual pada perangkat jaringan normal dan terputus sebelum membuka akses
  produksi.
- Pisahkan konfigurasi sandbox dan produksi di backend; lakukan rollout
  bertahap, pemantauan, rekonsiliasi, dan prosedur rollback.

## Hal yang Perlu Dibahas Sebelum Gateway Nyata

Implementasi tahap 1 tidak terblokir oleh keputusan ini. Untuk tahap integrasi
nyata, keputusan yang masih dibutuhkan adalah backend/domain yang akan dipakai,
apakah transaksi simulasi perlu dikecualikan dari omzet, serta aturan waktu
kedaluwarsa dan pembatalan QR. Midtrans Sandbox sudah dipilih sebagai provider
awal. Kredensial atau token tidak perlu dikirimkan; semuanya harus disimpan di
backend.
