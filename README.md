# PourPay

PourPay is a Flutter point-of-sale app for a small coffee shop. It provides a
cashier flow, local transaction history, and menu management for coffee and
snacks. This app is heavily using ai in the process of building.

## Features

- Browse, search, and filter the seeded coffee and snack menu.
- Customize coffee variants and manage a shopping cart.
- Check out dine-in or takeaway orders using cash or a QRIS confirmation flow.
- View transaction history and daily revenue.
- Add, edit, enable/disable, and delete menu items.
- Generate a receipt PDF and open the platform's print/preview dialog.

### Current limitations

- QRIS is a demonstration flow: the app displays a placeholder QR graphic and
  asks the cashier to confirm receipt. It is not connected to a payment provider.
- Products and transactions are stored locally with SQLite. There is no cloud
  sync or remote backup.
- The optional customer name is saved with the local transaction.
- Android release builds currently use the debug signing configuration. Set up
  production signing before distributing a release build.

## Requirements

- Flutter SDK with Dart `^3.13.4` (as declared in `pubspec.yaml`).
- For Android: Android Studio, Android SDK, and an Android emulator or device.
- For Windows desktop: Visual Studio with the Desktop development with C++
  workload.

## Get started

From the project directory:

```powershell
flutter pub get
flutter devices
```

### Run on an Android virtual device

1. In Android Studio, open **Device Manager** and choose **Create Virtual
   Device**.
2. Select a phone profile, install a system image if prompted, and start the
   virtual device.
3. Check its Flutter device ID and run the app:

```powershell
flutter devices
flutter run -d <device-id>
```

Replace `<device-id>` with the Android emulator ID shown by `flutter devices`,
for example `emulator-5554`. If it is the only connected device, `flutter run`
also selects it.

### Run on other supported targets

```powershell
flutter run -d windows
flutter run -d chrome
flutter run -d edge
```

For a physical Android phone, enable Developer options and USB debugging, connect
it to the computer, approve the debugging prompt, then run `flutter devices` and
`flutter run -d <device-id>`.

## Web SQLite

The web build uses `sqflite_common_ffi_web`. The SQLite WebAssembly and service
worker resources are included in `web/` and should be served alongside the app.
Use Flutter's development server or the normal Flutter web build:

```powershell
flutter run -d chrome
flutter build web
```

After changing web database resources, fully restart the app rather than relying
on hot reload. Browser transactions are stored in browser-managed local storage;
clearing the site's browser data can remove them.

## Validate and build

```powershell
flutter analyze
flutter test
flutter build apk --debug
flutter build web
```

Widget tests use `sqflite_common_ffi` as a local SQLite backend.

## Project structure

```text
lib/
  core/        Theme, colors, and currency formatting
  data/        Seed menu items
  database/    SQLite initialization and queries
  models/      Product, cart item, and transaction models
  providers/   Cart, product, and transaction state
  screens/     Cashier, checkout, history, and menu management
  services/    Receipt PDF generation
  widgets/     Reusable menu and coffee-variant widgets
web/           Flutter web entry point and SQLite web resources
test/          Widget and provider tests
```

## Local data and privacy

The app currently stores menu and transaction data on the device/browser and
does not implement a remote upload or sync service. Treat transaction records
and customer names as sensitive. The repository `.gitignore` excludes local
database files, receipt/export folders, environment files, and signing
credentials from normal Git tracking. `.gitignore` is not a security boundary:
review staged files before committing and do not force-add local records or
secrets.
