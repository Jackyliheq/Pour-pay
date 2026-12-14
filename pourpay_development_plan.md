# PourPay — Point of Sale (POS) Development Plan

> **Scope update:** Target deployment is Flutter Web on Vercel, with Supabase
> Auth/PostgreSQL and local SQLite/IndexedDB for offline use. The agreed
> payment gateway is Midtrans Sandbox only. The current implementation status
> and decisions are documented in [plan_backend.md](./plan_backend.md),
> [plan_database.md](./plan_database.md), and [plan-payment.md](./plan-payment.md).
> This is the original UI blueprint; its static QRIS, hard-delete, and
> local-only descriptions are superseded by those plans.

## 1. Project Overview & Product Philosophy
* **App Name:** PourPay
* **Target Platform:** Flutter Web on Vercel (Android/Windows are optional)
* **Domain:** Coffee Shop & Light Snacks Cashier (POS) — Studi Kasus UMKM
* **Core Philosophy (Focused Cashier + Complete UMKM Management):**
  * **Pemisahan Peran via Bottom Navigation (3 Tab):** Layar utama **Kasir** tetap dirancang **bebas dari fitur berlebihan (anti-bloat)** agar penjaga kasir dapat melayani pembeli dalam hitungan detik, sementara fitur **Riwayat & Omzet** serta **Kelola Menu (Full CRUD)** ditempatkan pada tab terpisah untuk pemilik UMKM.
  * **Full CRUD & Data Integrity:** Daftar menu Kopi dan Makanan Ringan disimpan secara dinamis di database lokal SQLite sehingga pemilik kedai dapat menambah menu baru, mengubah harga, menandai stok habis, maupun menghapus menu secara langsung dari aplikasi.
  * **Offline-First Architecture:** Seluruh data menu dan transaksi disimpan ke database lokal SQLite (`sqflite`) dengan kolom penanda `sync_status` agar siap disambungkan ke REST API / server di masa mendatang.

## 2. Role Model & UX Reference
1. **Moka POS:** Tata letak katalog grid berbasis kategori (`Semua`, `Kopi`, `Makanan Ringan`) dengan foto produk bersih berlatar putih serta *bottom sheet* kustomisasi varian minuman.
2. **Square Point of Sale:** Alur transaksi 3 langkah (*Pilih Menu -> Pilih Cash / QRIS -> Struk PDF / Selesai*) dengan tombol pecahan uang tunai otomatis.
3. **Kasir Pintar:** Desain *mobile-first* vertikal (*portrait*) yang nyaman dioperasikan dengan satu tangan, dilengkapi rekap omzet harian dan manajemen katalog produk lokal.

## 3. Design System & Color Palette
Gunakan konstanta warna berikut di `lib/core/app_colors.dart`:

| Token Name | Hex Code | Usage |
| :--- | :--- | :--- |
| `primaryEspresso` | `#2C1E16` | AppBar, teks judul, harga utama, dan kartu total omzet |
| `accentAmber` | `#D97706` | Tombol aksi utama (`Lihat Pesanan`, `Bayar`, `+ Tambah Menu`), tab aktif |
| `accentTeal` | `#0D9488` | Status transaksi berhasil, badge QRIS, tombol `Lihat & Cetak Struk PDF` |
| `backgroundCream` | `#FAF8F5` | Latar belakang utama layar (`scaffoldBackgroundColor`) |
| `surfaceWhite` | `#FFFFFF` | Latar belakang kartu produk (menyatu dengan foto produk berlatar putih) |
| `textMuted` | `#6B7280` | Subtitle varian, label pendukung, dan placeholder pencarian |

## 4. Tech Stack & Packages (`pubspec.yaml`)
Gunakan paket Flutter yang stabil dan ramah untuk pengembangan modular:
* **State Management:** `provider` (mengelola state Keranjang, Produk CRUD, dan Riwayat Transaksi)
* **Local Database (Offline-First):** `sqflite` & `path`
* **PDF Receipt Generation & Preview:** `pdf` & `printing` (preview struk, simpan PDF, cetak via OS print service, dan share ke WhatsApp)
* **Image Picker (Opsional untuk CRUD Menu):** `image_picker` (memilih foto produk baru dari galeri HP selain pilihan aset bawaan)
* **Formatting & Utilities:** `intl` (format mata uang `Rp` dan filter tanggal harian)

```yaml
dependencies:
  flutter:
    sdk: flutter
  provider: ^6.1.2
  sqflite: ^2.3.3
  path: ^1.9.0
  pdf: ^3.11.1
  printing: ^5.13.3
  image_picker: ^1.1.2
  intl: ^0.19.0
```

## 5. Folder Architecture (`lib/`)
```text
lib/
├── main.dart
├── core/
│   ├── app_colors.dart               # Definisi palet warna #2C1E16, #D97706, #0D9488, #FAF8F5
│   ├── app_theme.dart                # ThemeData Material 3
│   └── currency_formatter.dart       # Helper format Rupiah (contoh: Rp 18.000)
├── models/
│   ├── product_model.dart            # Model menu Kopi & Makanan Ringan (mendukung SQLite Map)
│   ├── cart_item_model.dart          # Model item di keranjang beserta varian terpilih
│   └── transaction_model.dart        # Model header & detail transaksi untuk SQLite & PDF
├── database/
│   └── database_helper.dart          # Inisialisasi SQLite, seeding menu awal, CRUD Produk & Transaksi
├── data/
│   └── seed_products.dart            # Data awal menu Kopi & Makanan Ringan + path asset foto
├── providers/
│   ├── product_provider.dart         # State CRUD Menu (Create, Read, Update, Toggle Stok, Delete)
│   ├── cart_provider.dart            # State keranjang, kalkulasi subtotal, cash & kembalian
│   └── transaction_provider.dart     # State simpan transaksi, rekap omzet harian, & filter riwayat
├── services/
│   └── pdf_receipt_service.dart      # Generator dokumen PDF struk ukuran 58mm/A6
├── screens/
│   ├── main_navigation_screen.dart   # Wrapper BottomNavigationBar (Kasir, Riwayat, Kelola)
│   ├── cashier_screen.dart           # Tab 1: Layar utama kasir (Search, Kategori, Grid Menu, Cart Bar)
│   ├── checkout_screen.dart          # Layar ringkasan pesanan, Cash/QRIS, & proses bayar
│   ├── receipt_success_screen.dart   # Layar sukses transaksi + tombol Preview/Print PDF
│   ├── history_screen.dart           # Tab 2: Ringkasan Omzet Harian & Filter Riwayat Transaksi
│   ├── manage_menu_screen.dart       # Tab 3: Daftar Kelola Menu (Search, Filter, Switch Stok, Hapus)
│   └── product_form_screen.dart      # Form Tambah & Edit Menu (Create & Update SQLite)
└── widgets/
    ├── product_card.dart             # Kartu produk di layar kasir (dengan badge 'Habis' jika nonaktif)
    ├── coffee_variant_sheet.dart     # Bottom sheet kustomisasi varian kopi (Hot/Iced, dll)
    └── qris_payment_dialog.dart      # Modal menampilkan gambar QRIS statis toko + konfirmasi
```

## 6. Database Schema (SQLite Offline-First)
Database memiliki 3 tabel utama yang diinisialisasi pada `DatabaseHelper`:

1. **Tabel `products` (Mendukung Full CRUD Kelola Menu):**
   * `id` (INTEGER PRIMARY KEY AUTOINCREMENT)
   * `name` (TEXT NOT NULL)
   * `category` (TEXT NOT NULL — `'Kopi'` atau `'Makanan Ringan'`)
   * `price` (INTEGER NOT NULL)
   * `image_path` (TEXT NOT NULL — path aset `assets/images/...` atau path file lokal dari galeri)
   * `is_asset` (INTEGER DEFAULT 1 — `1` jika dari `assets/`, `0` jika dari file lokal/galeri)
   * `has_variants` (INTEGER DEFAULT 1 — `1` untuk Kopi agar muncul modal varian, `0` untuk Makanan Ringan)
   * `is_available` (INTEGER DEFAULT 1 — `1` = Tersedia, `0` = Habis)
   * `created_at` (TEXT — ISO8601 timestamp)
   * *Catatan Seeding:* Saat `onCreate` SQLite pertama kali dijalankan, masukkan 6 data awal dari `seed_products.dart`.

2. **Tabel `transactions` (Header Transaksi & Sumber Rekap Omzet Harian):**
   * `id` (INTEGER PRIMARY KEY AUTOINCREMENT)
   * `invoice_no` (TEXT UNIQUE — format: `PP-YYYYMMDD-XXXX`)
   * `order_type` (TEXT — `'DINE_IN'` atau `'TAKEAWAY'`)
   * `customer_name` (TEXT — nama pelanggan di cup atau nomor meja)
   * `total_amount` (INTEGER)
   * `payment_method` (TEXT — `'CASH'` atau `'QRIS'`)
   * `cash_received` (INTEGER)
   * `change_amount` (INTEGER)
   * `sync_status` (TEXT DEFAULT `'PENDING'` — `'PENDING'` | `'SYNCED'`)
   * `created_at` (TEXT — ISO8601 timestamp `YYYY-MM-DDTHH:mm:ss`)

3. **Tabel `transaction_items` (Detail Item per Struk):**
   * `id` (INTEGER PRIMARY KEY AUTOINCREMENT)
   * `transaction_id` (INTEGER FOREIGN KEY -> `transactions.id` ON DELETE CASCADE)
   * `product_id` (INTEGER)
   * `product_name` (TEXT)
   * `variant_summary` (TEXT — contoh: `"Iced, Large, Less Sugar, +Oat Milk"`)
   * `unit_price` (INTEGER)
   * `qty` (INTEGER)
   * `subtotal` (INTEGER)

## 7. Assets Configuration (`pubspec.yaml`)
Pastikan folder aset berikut didaftarkan di `pubspec.yaml`:
```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/images/
```

Daftar file gambar awal di `assets/images/`:
* `kopi_susu_aren.png` (Kopi Susu Gula Aren — Rp 18.000 — Kategori: `Kopi`)
* `caffe_latte.png` (Caffe Latte — Rp 22.000 — Kategori: `Kopi`)
* `iced_americano.png` (Americano — Rp 16.000 — Kategori: `Kopi`)
* `cappuccino.png` (Cappuccino — Rp 22.000 — Kategori: `Kopi`)
* `croissant.png` (Butter Croissant — Rp 25.000 — Kategori: `Makanan Ringan`)
* `kentang_goreng.png` (Kentang Goreng — Rp 18.000 — Kategori: `Makanan Ringan`)
* `qris_static.png` (Gambar kode QRIS statis milik kedai; gunakan placeholder widget/QR icon jika file belum diganti pemilik)

## 8. Feature & Screen Specifications

### A. Navigasi Utama (`MainNavigationScreen`)
* Menggunakan `BottomNavigationBar` dengan 3 tab utama:
  1. **Kasir** (`Icons.point_of_sale`) -> `CashierScreen`
  2. **Riwayat** (`Icons.receipt_long`) -> `HistoryScreen`
  3. **Kelola** (`Icons.inventory_2_outlined`) -> `ManageMenuScreen`
* Warna item aktif `#D97706`, warna item tidak aktif `#6B7280`, latar `#FFFFFF`.

### B. Tab 1 — Layar Utama Kasir (`CashierScreen`)
* **AppBar:** Judul `PourPay` (`#2C1E16`) dengan subtitle kecil *"Coffee & Snack POS"*.
* **Search & Filter:**
  * Kolom pencarian real-time berdasarkan nama menu.
  * Chip filter kategori horizontal: `Semua`, `Kopi`, `Makanan Ringan`.
* **Grid Menu (2 Kolom) — Terhubung ke `ProductProvider` (SQLite):**
  * Menampilkan foto produk (`Image.asset` jika `isAsset == true`, atau `Image.file` jika dari galeri), nama item, dan harga.
  * **Status Stok Habis:** Jika `isAvailable == false`, kartu produk ditampilkan agak redup dengan badge merah **"Habis"** dan tidak dapat diketuk.
  * **Perilaku Ketuk Item Tersedia:**
    * Jika `hasVariants == true` (`Kopi`): Membuka `CoffeeVariantSheet`.
    * Jika `hasVariants == false` (`Makanan Ringan`): Langsung masuk ke keranjang (+1 qty) dengan feedback snackbar singkat.
* **Floating Bottom Cart Bar:** Muncul otomatis saat keranjang tidak kosong, menampilkan total jumlah item, total harga sementara, dan tombol `#D97706` bertuliskan **"Lihat Pesanan →"**.

### C. Kustomisasi Varian Kopi (`CoffeeVariantSheet`)
Muncul sebagai `ModalBottomSheet` saat kasir mengetuk menu kopi:
1. **Suhu (Wajib, Single Select):** `Iced` (default) | `Hot`
2. **Ukuran (Wajib, Single Select):** `Regular (+Rp 0)` (default) | `Large (+Rp 5.000)`
3. **Kadar Gula (Wajib, Single Select):** `Normal Sugar` (default) | `Less Sugar` | `No Sugar`
4. **Add-Ons (Opsional, Multi Select):** `Extra Espresso Shot (+Rp 6.000)` | `Oat Milk (+Rp 8.000)`
5. **Tombol Konfirmasi:** `"Tambah ke Pesanan • Rp [Harga Akhir]"` (`#D97706`).

### D. Layar Checkout & Pembayaran (`CheckoutScreen`) & Struk PDF (`ReceiptSuccessScreen`)
* **Identitas Pesanan:** Toggle `Takeaway` / `Dine-In` + nama dan umur
  pelanggan opsional; nomor meja disimpan terpisah.
* **Daftar Item Keranjang:** Menampilkan nama item, ringkasan varian, harga satuan, serta tombol `-` dan `+` untuk mengubah jumlah atau menghapus item.
* **Pilihan Metode Pembayaran:**
  1. **Cash (Tunai):** Input nominal uang diterima + **Tombol Pecahan Cepat** (`Uang Pas`, `Rp 20.000`, `Rp 50.000`, `Rp 100.000`) + kalkulasi otomatis nominal **Kembalian**.
  2. **QRIS (Midtrans Sandbox):** Memerlukan backend aktif dan sesi
     terautentikasi. Backend membuat QR dinamis dan memverifikasi status melalui
     Midtrans/webhook. QRIS pending tidak dihitung lunas dari konfirmasi kasir.
     Tanpa backend, QRIS nonaktif dan pembayaran tunai tetap tersedia.
* **Layar Sukses (`ReceiptSuccessScreen`):** Menampilkan ikon centang sukses (`#0D9488`), Nomor Invoice, Total Bayar, Metode Pembayaran, Kembalian, tombol **"Lihat & Cetak Struk (PDF)"** (`Printing.layoutPdf(...)`), dan tombol **"Transaksi Baru"**.

### E. Tab 2 — Layar Riwayat & Ringkasan Omzet Harian (`HistoryScreen`)
* **Header Ringkasan Omzet (3 Kartu Statistik):**
  1. **Total Omzet Hari Ini** (Card utama berlatar `#2C1E16` dengan teks putih/emas — akumulasi `total_amount` transaksi tanggal hari ini).
  2. **Total Tunai / Cash** (Card beraksen `#D97706` — akumulasi transaksi `payment_method == 'CASH'` hari ini).
  3. **Total QRIS** (Card beraksen `#0D9488` — akumulasi transaksi `payment_method == 'QRIS'` hari ini).
* **Filter & Pencarian SQLite:**
  * Filter tanggal: Chip `Hari Ini` (default) vs `Semua Transaksi`.
  * Search bar pencarian berdasarkan **Nomor Invoice** atau **Nama Pelanggan** (menggunakan query SQLite `WHERE ... LIKE`).
* **Daftar Riwayat Transaksi:** Menampilkan kartu setiap transaksi (No. Invoice, jam transaksi, badge `CASH`/`QRIS`, total rupiah) dengan tombol ikon PDF untuk **melihat/mencetak ulang struk**.

### F. Tab 3 — Layar Kelola Menu / Full CRUD (`ManageMenuScreen` & `ProductFormScreen`)
* **Read (Daftar Produk):** Menampilkan seluruh menu dari tabel `products` SQLite lengkap dengan pencarian dan filter kategori.
* **Quick Update (Toggle Ketersediaan Stok):** Setiap baris item memiliki komponen `Switch` (`Tersedia` / `Habis`) untuk memperbarui status `is_available` di SQLite secara instan tanpa membuka form.
* **Create (`+ Tambah Menu`):**
  * Floating Action Button `#D97706` membuka `ProductFormScreen`.
  * Input Form: **Nama Menu**, **Kategori** (`Kopi` / `Makanan Ringan`), **Harga Jual (Rp)**, **Switch Kustomisasi Varian Hot/Iced** (otomatis aktif jika kategori `Kopi`), dan **Pilih Gambar** (bisa memilih salah satu ikon/foto dari `assets/images/` bawaan atau mengambil foto dari galeri HP via `image_picker`).
* **Update (Edit Menu):** Mengetuk kartu menu di halaman Kelola akan membuka `ProductFormScreen` dalam mode Edit untuk memperbarui nama, harga, kategori, atau gambar ke SQLite.
* **Archive (Arsip Menu):** Menu tidak dijual lagi tetapi dipertahankan untuk
  riwayat transaksi dan dapat dipulihkan.

## 9. Step-by-Step Implementation Guide for VS Code
Gunakan urutan prompt berikut secara bertahap di VS Code agar kode tergenerate rapi tanpa error:

* **Step 1 (Setup & Theme):** Buat struktur folder `lib/`, tambahkan dependencies ke `pubspec.yaml`, dan buat `app_colors.dart`, `app_theme.dart`, serta `currency_formatter.dart`.
* **Step 2 (Models & Seed Data):** Buat `product_model.dart`, `cart_item_model.dart`, `transaction_model.dart`, dan `seed_products.dart`.
* **Step 3 (SQLite Database & Providers):** Implementasikan `database_helper.dart` (tabel `products`, `transactions`, `transaction_items` + seeding awal), `product_provider.dart`, `cart_provider.dart`, dan `transaction_provider.dart`, lalu hubungkan `MultiProvider` di `main.dart`.
* **Step 4 (Navigation, Cashier & Variant UI):** Buat `main_navigation_screen.dart` (3 tab), `product_card.dart`, `coffee_variant_sheet.dart`, dan `cashier_screen.dart`.
* **Step 5 (Checkout, Cash/QRIS & PDF Receipt):** Buat `checkout_screen.dart`, `pdf_receipt_service.dart`, dan `receipt_success_screen.dart`.
* **Step 6 (History & Daily Omzet Recap):** Buat `history_screen.dart` lengkap dengan 3 kartu ringkasan omzet harian, filter tanggal, pencarian invoice, dan cetak ulang PDF.
* **Step 7 (Full CRUD Kelola Menu):** Buat `manage_menu_screen.dart` dan `product_form_screen.dart` (Create, Read, Update, Toggle Stok Habis, dan Delete menu di SQLite).