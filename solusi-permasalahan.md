# Panduan Solusi Permasalahan PourPay

Dokumen ini mencatat gejala yang dilaporkan saat aplikasi dijalankan di Chrome,
temuan dari rekaman layar, dan perbaikan yang sudah diterapkan. Rekaman layar
`PourPay - Google Chrome 2026-11-30 11-16-06.mp4` sudah diperiksa.

## Temuan yang Terkonfirmasi dari Rekaman

Sekitar detik ke-20, layar merah Flutter menampilkan:

> `Could not find the correct Provider<CartProvider> above this CheckoutScreen`

Ini mengonfirmasi bahwa error tombol “Lihat Pesanan” adalah **cakupan provider**,
bukan error SQLite. Sebelumnya, `MultiProvider` di [main.dart](./lib/main.dart)
berada di dalam `MaterialApp.home`, sehingga route checkout tidak dapat membaca
`CartProvider`. Cakupan provider tersebut sekarang sudah diperbaiki.

Rekaman juga menunjukkan produk beserta gambar sudah tampil di kasir, sedangkan
tab Riwayat dan Kelola menampilkan spinner. Jadi aset seed berhasil dimuat untuk
kasir; layar pemilik mempunyai masalah pemuatan data terpisah.

## Ringkasan Penyebab dan Perbaikan

1. **Terkonfirmasi dan diperbaiki — Provider berada di cakupan route yang
   salah.** `MultiProvider` sekarang membungkus `MaterialApp`, sehingga checkout
   dan modal kopi mewarisi cart yang sama.
2. **SQLite web kekurangan resource wajib.** `web/sqlite3.wasm` dan
   `web/sqflite_sw.js` tidak ada. Keduanya sudah dibuat dengan setup resmi paket
   `sqflite_common_ffi_web`.
3. **Pemuatan database ditangani lebih aman.** Riwayat selalu mengakhiri loading,
   query diberi batas waktu, error ditampilkan dengan aksi coba lagi, dan
   katalog kasir/Kelola dapat dicari serta difilter dari data yang sudah dimuat.

## Perbaikan yang Sudah Diterapkan

- Provider produk, cart, dan transaksi sekarang mencakup halaman, modal, serta
  route navigasi.
- Filter kategori dan pencarian menu/riwayat berjalan lokal dan tidak
  menjalankan query database pada setiap ketikan.
- Pemuatan katalog dan riwayat dideduplikasi, diberi timeout, dan selalu
  memulihkan status loading. Error database dicatat dan ditampilkan dengan
  tombol coba lagi.
- Seed produk tetap tampil bila pembacaan database gagal. Aksi CRUD menu
  dinonaktifkan sampai pembacaan database berhasil, agar item seed tanpa ID
  SQLite tidak dapat diedit atau dihapus seolah-olah sudah tersimpan.
- Hasil CRUD diperbarui pada tampilan setelah mutasi berhasil; bila reload gagal,
  error pemuatan ditampilkan tanpa menganggap mutasi database gagal.
- Gambar galeri web disimpan sebagai data URI dan ditampilkan kembali sebagai
  bytes, sementara platform native tetap memakai path file.
- Resource SQLite web yang diperlukan tersedia di [web/sqlite3.wasm](./web/sqlite3.wasm)
  dan [web/sqflite_sw.js](./web/sqflite_sw.js).

## 1. Memilih Kopi Menyebabkan Error

### Kemungkinan penyebab

`CoffeeVariantSheet` dibuka sebagai modal route dan membaca `CartProvider` dari
konteks modal. Sebelum perbaikan, provider berada di dalam route halaman awal,
sehingga modal dan checkout dapat tidak menemukannya. Rekaman secara spesifik
merekam kegagalan pada `CheckoutScreen`; cakupan yang sama juga dipakai modal
varian.

### Solusi

- `MultiProvider` sekarang membungkus `MaterialApp`, jadi modal mewarisi cart
  yang dipakai halaman kasir.
- Setelah perbaikan, uji kopi dengan pilihan default dan dengan Large/add-on.
  Pastikan jumlah serta harga keranjang berubah sesuai harga varian.

## 2. Tombol “Lihat Pesanan” Menampilkan Error

### Kemungkinan penyebab

Penyebabnya sudah terkonfirmasi dari rekaman: Checkout adalah route baru, tetapi
error Flutter menyatakan `Provider<CartProvider>` tidak ditemukan di atas
`CheckoutScreen`. Ini terjadi sebelum `MultiProvider` dipindah ke atas
`MaterialApp`.

### Solusi

- Perbaikan cakupan provider sudah diterapkan dan diuji dengan alur kopi →
  cart → checkout.
- Checkout menggunakan cart yang sama dengan kasir.
- Tombol pembayaran tetap harus memvalidasi keranjang serta nominal tunai.
- Jika transaksi tersimpan tetapi layar sukses tidak terbuka, periksa apakah
  error terjadi saat memuat ulang daftar transaksi setelah penyimpanan. Refresh
  riwayat kini ditangani terpisah dari penyimpanan transaksi.
- Pastikan tombol
  pembayaran nonaktif ketika nominal tunai kurang.

## 3. Pencarian dan Filter Kategori Tidak Mengubah Menu

### Kemungkinan penyebab

Pencarian dan kategori sebelumnya mengirim query SQLite pada setiap perubahan.
Masalah pemuatan database membuat kontrol tampak tidak bereaksi.

### Solusi

- Search dan kategori sekarang memfilter katalog yang sudah dimuat di memori,
  sehingga interaksi tidak menjalankan query database berulang kali.
- Jika data katalog gagal dimuat dari SQLite, kasir tetap menampilkan seed dan
  banner error dengan tombol coba lagi.
- Verifikasi hasil:
  - `Semua` menampilkan semua produk.
  - `Kopi` hanya menampilkan produk kategori Kopi.
  - `Makanan Ringan` hanya menampilkan snack.
  - Pencarian nama menghasilkan daftar yang sesuai dan dapat dikosongkan.

## 4. Tab Riwayat Terus Loading

### Kemungkinan penyebab

Rekaman memperlihatkan spinner tetap tampil setelah tab Riwayat dibuka. Sebelum
perbaikan, kegagalan query dapat meninggalkan `isLoading` aktif. SQLite web juga
belum memiliki file worker/WASM yang diwajibkan paketnya.

### Solusi

- Loading sekarang selalu berakhir lewat `finally`, query memiliki timeout,
  permintaan yang sama dideduplikasi, dan error tampil dengan tombol “Coba Lagi”.
- Search riwayat dilakukan lokal setelah daftar transaksi dimuat.
- Resource SQLite web yang sebelumnya hilang sudah dibuat; runtime-nya tetap
  perlu dicoba di Chrome.
- Uji juga keadaan riwayat kosong; layar harus menunjukkan pesan “Belum ada
  transaksi”, bukan spinner.

## 5. Tab Kelola Tidak Menampilkan Menu dan Pencarian Error

### Kemungkinan penyebab

Tab Kelola memakai tabel `products` yang sama dengan kasir. Jika database gagal,
kontrol CRUD pada seed tidak boleh beroperasi karena data fallback belum memiliki
ID SQLite.

### Solusi

- Error pemuatan sekarang terpisah dari state kosong/loading dan menyediakan
  tombol coba lagi.
- Menu fallback tampil, tetapi tambah/edit/toggle/hapus dinonaktifkan hingga
  database berhasil dimuat. Setelah mutasi berhasil, daftar lokal diperbarui
  lalu disinkronkan kembali dari database.
- Filter dan search Kelola berjalan lokal.
- Gambar galeri web disimpan sebagai data URI; platform native tetap memakai
  file path.

## 6. “Menu Gagal Disimpan” Saat Menambah Menu

### Kemungkinan penyebab

Pesan tersebut bersifat umum dan menutupi error aslinya. Penyebab yang perlu
diperiksa termasuk database belum terbuka, tabel belum tersedia, validasi atau
constraint database, dan pemrosesan gambar yang berbeda pada web.

### Solusi

- Exception insert/update sekarang dicatat di debug log dan ditampilkan sebagai
  feedback; kegagalan refresh tidak lagi mengubah mutasi sukses menjadi
  kegagalan simpan.
- Validasi nama dan harga tetap dilakukan sebelum operasi database.
- Pemilih galeri menangani error dan preview gambar web/native memakai jalur
  platform yang sesuai.
- Verifikasi operasi tambah, edit, dan hapus pada Android/iOS dan web secara
  terpisah.

## 7. Validasi Khusus untuk SQLite di Chrome

SQLite native (`sqflite`) tidak dapat diasumsikan bekerja di browser sama seperti
di Android/iOS. Paket SQLite web membutuhkan `sqlite3.wasm` dan `sqflite_sw.js`
di samping `web/index.html`. Sebelumnya kedua file ini tidak tersedia; keduanya
sekarang sudah dibuat menggunakan:

```powershell
dart run sqflite_common_ffi_web:setup
```

Setelah build web, pastikan kedua file berada di output folder `build/web` dan
berhasil dimuat (HTTP 200) oleh server. Jika masih gagal, periksa browser
DevTools → **Console** dan **Network** untuk error worker/WASM/database. Setelah
database terbuka, uji seed menu, pencarian, simpan transaksi, dan baca ulang
riwayat.

## Validasi dan Batasan

Sudah dijalankan:

- `flutter analyze` — lulus.
- `flutter test` — 6 test lulus, termasuk pembacaan seed dan riwayat SQLite
  melalui backend FFI, filter katalog, serta alur kopi → cart → checkout.
- `flutter build web` — lulus.
- `flutter build apk --debug` — lulus.

Test memakai `sqflite_common_ffi` agar operasi SQLite dapat dijalankan pada
widget test; database FFI menggunakan direktori `.dart_tool` dan tidak
menggantikan database aplikasi.

Setelah perubahan provider dan resource web ini, hentikan proses lama dan
jalankan ulang aplikasi secara penuh (bukan hanya hot reload), misalnya dengan
`flutter run -d chrome`. Build memastikan aplikasi dapat dikompilasi dan
resource worker/WASM tersedia; runtime SQLite di browser tetap perlu diuji pada
Chrome. Jika banner error database masih muncul setelah 15 detik, periksa
browser DevTools → **Console** dan **Network**. Eksekusi interaktif pada
perangkat Android belum diverifikasi setelah perubahan ini.
