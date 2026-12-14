# PourPay

PourPay is a Flutter point-of-sale app for one coffee-shop outlet. It supports
offline cash sales in the browser, with optional Vercel and Supabase services
for accounts, synchronized products and transactions, and Midtrans Sandbox QRIS.

## Features

- Browse, search, filter, and manage coffee and snack products.
- Customize coffee variants and manage a shopping cart.
- Check out dine-in or takeaway orders using cash; authenticated online users
  can create a Midtrans Sandbox QRIS payment.
- Store local transactions in SQLite/IndexedDB, retry cash transaction and menu
  sync, and download server-side transaction history to the local database.
- View transaction history and daily revenue.
- Record optional customer name and age in years; those fields are cleared after
  365 days while sale details are retained.
- Archive removed products so transaction history remains intact.
- Generate receipt PDFs and open the platform's print/preview dialog.

## Current implementation status and limitations

- The backend foundations are implemented, but cloud use is unavailable until
  the Supabase project, Vercel deployment, environment variables, and owner
  account are configured. The app keeps offline cash checkout available.
- QRIS is restricted to Midtrans Sandbox and is disabled unless the app is built
  with backend support and an authenticated account. A Sandbox payment has not
  been verified against a provisioned merchant account.
- Sync downloads up to the latest 500 server transactions per run. Historical
  SQLite transactions, existing cashier profiles, and custom product images
  have not been imported or uploaded. Product conflict/version handling for
  concurrent owner edits is not implemented.
- Customer name and age retention runs locally at app startup and on the server
  through a scheduled Vercel function. Backup retention is still a deployment
  decision; configure it to meet the agreed privacy policy.
- Browser data is isolated by origin (scheme, host, and port). A different
  development port or deployment domain uses a different IndexedDB database.
  Clearing browser site data can remove the local copy.
- Android release builds currently use the debug signing configuration. Set up
  production signing before distributing an Android release.

## Requirements

- Flutter SDK with Dart `^3.13.4` (as declared in `pubspec.yaml`).
- Node.js 22 or later and npm for backend checks and Vercel builds.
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

## Vercel and Supabase setup

1. Create a Supabase project and apply
   `supabase/migrations/202612140001_initial_schema.sql` using the Supabase CLI
   or SQL editor. Keep the service-role key server-side.
2. Create the initial owner in Supabase Auth. Add the owner's Auth UUID to the
   profile table:

   ```sql
   insert into public.user_profiles (id, role)
   values ('<AUTH_USER_UUID>', 'owner');
   ```

3. Import this repository as a Vercel project. The project builds with
   `npm run build`, which type-checks the functions and runs a release Flutter
   web build. On Linux, the build helper downloads Flutter 3.47.5 if it is not
   already installed.
4. Configure these Vercel environment variables for Preview and Production:

   | Variable | Purpose |
   | --- | --- |
   | `SUPABASE_URL` | Supabase project URL |
   | `SUPABASE_ANON_KEY` | Public Supabase key used for server-side Auth calls |
   | `SUPABASE_SERVICE_ROLE_KEY` | Server-only database access |
   | `MIDTRANS_SERVER_KEY` | Midtrans Sandbox server key |
   | `MIDTRANS_ENV` | Must be `sandbox`; live mode is intentionally rejected |
   | `CRON_SECRET` | Secret used to authorize the scheduled retention job |
   | `FLUTTER_BACKEND_ENABLED` | Set to `true` to enable account and cloud features |
   | `FLUTTER_API_BASE_URL` | Leave empty to use same-origin `/api/v1` routes |

   Never commit real values or expose `SUPABASE_SERVICE_ROLE_KEY` or
   `MIDTRANS_SERVER_KEY` to Flutter/browser code.
5. In Midtrans Sandbox, configure the notification URL as
   `https://<your-domain>/api/v1/webhooks/midtrans`. The scheduled retention
   endpoint is `/api/v1/cron/retention`.
6. Deploy a Preview first. Verify login, cash sync, product sync, payment
   webhook/status, and retention before using the Production domain. Do not
   enable live payments without a separate approved cutover.

The Supabase region/domain, backup retention, source Chrome origin for historical
import, and product conflict policy still need to be decided. Historical data
must not be assumed to have been imported.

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
npm ci
npm run build
npm test
npm audit
```

Widget tests use `sqflite_common_ffi` as a local SQLite backend. `npm run build`
also builds the Flutter web application.

## Project structure

```text
api/v1/       Vercel Functions for auth, products, transactions, payments
lib/          Flutter app, local SQLite, providers, screens, and widgets
src/server/   Server-side Supabase and Midtrans helpers
supabase/     PostgreSQL migration
test/         Flutter widget and provider tests
tests/        Backend tests
web/          Flutter web entry point and SQLite web resources
```

## Local data and privacy

Customer name and age are optional transaction fields; no date of birth,
telephone number, or customer email is collected. Do not put customer details
in logs or commit local database files. The repository `.gitignore` excludes
local database files and environment credentials from normal Git tracking, but
it is not a security boundary: review staged files before committing.
