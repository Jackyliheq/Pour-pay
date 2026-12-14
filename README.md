# PourPay

PourPay is a Flutter point-of-sale app for one coffee-shop outlet. It supports
local cash sales, menu management, cashier profiles, transaction history, and
PDF receipts. All application data stays in the device's local SQLite database.

## Features

- Browse, search, filter, and manage coffee and snack products.
- Customize coffee variants and manage a shopping cart.
- Check out dine-in or takeaway orders using cash.
- Store products, cashier profiles, and transactions in SQLite/IndexedDB.
- View transaction history and daily revenue.
- Record optional customer name and age in years; those fields are cleared after
  365 days while sale details are retained.
- Archive removed products so transaction history remains intact.
- Generate receipt PDFs and open the platform's print/preview dialog.

## Current implementation status

- The app is local-only. It has no Vercel deployment, cloud backend, account
  login, cloud synchronization, or online payment gateway.
- Checkout supports cash. Previously saved local transactions and cashier
  profiles remain in SQLite/IndexedDB.
- Customer name and age retention runs locally at app startup. Backup retention
  is the device/browser owner's responsibility.
- Browser data is isolated by origin (scheme, host, and port). A different
  development port or deployment domain uses a different IndexedDB database.
  Clearing browser site data can remove the local copy.
- Android release builds currently use the debug signing configuration. Set up
  production signing before distributing an Android release.

## Requirements

- Flutter SDK with Dart `^3.13.4` (as declared in `pubspec.yaml`).
- For Android: Android Studio, Android SDK, and an Android emulator or device.
- For Windows desktop: Visual Studio with the Desktop development with C++
  workload.

## Get started

```powershell
flutter pub get
flutter devices
flutter run -d chrome
```

For Android or Windows, use the device ID shown by `flutter devices`:

```powershell
flutter run -d <device-id>
flutter run -d windows
```

## Web SQLite

The web build uses `sqflite_common_ffi_web`. SQLite WebAssembly and service
worker resources are included in `web/` and must be served with the app.
Browser transactions are stored in IndexedDB. Use the same exact origin to
access the same local database:

```powershell
flutter run -d chrome
flutter build web
```

After changing web database resources, fully restart the app instead of relying
on hot reload. Clearing site data or changing the origin can make the local
database unavailable.

## Validate and build

```powershell
dart format lib test
flutter analyze --no-pub
flutter test --no-pub
```

Widget tests use `sqflite_common_ffi` as a local SQLite backend.

## Project structure

```text
lib/          Flutter app, local SQLite, providers, screens, and widgets
test/         Flutter widget and provider tests
web/          Flutter web entry point and SQLite web resources
```

## Local data and privacy

Customer name and age are optional transaction fields; no date of birth,
telephone number, or customer email is collected. Do not put customer details
in logs or commit local database files. The repository `.gitignore` excludes
local database files and environment credentials from normal Git tracking, but
it is not a security boundary: review staged files before committing.
