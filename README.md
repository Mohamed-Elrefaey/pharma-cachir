# PharmaPOS

[Download the Windows demo](https://github.com/Mohamed-Elrefaey/pharma-cachir/releases/download/v1.0-demo/PharmaPOS-windows-demo.zip). It is a debug-signed sideload build with no printer support, and it needs no GitHub account.

Point of sale and inventory for Egyptian pharmacies, built with Flutter for Windows and made to run fully offline on the shop machine.

![logo](assets/images/logopharma.png)

## What it does

- Fast cashier: global barcode capture, discount in EGP, prescription number, negative sales, blocked expired items
- Unified inventory with expiry batches and FIFO deduction, low stock and expiry alerts, documented stocktakes
- Products with or without a barcode (internal EAN-13 with the 200 prefix), Excel import and export
- Suppliers and purchase orders with a full status flow, partial or full receiving, credit balances
- Shifts with daily numbering, Z report, automatic recovery after a crash
- Thermal ESC/POS raster printing (576 px) with Arabic through WinSpool
- Live reports, dashboard, and automatic backups keeping the last 7

## Tech stack

- Flutter (Windows desktop) with Riverpod
- Drift and SQLite on a background isolate, prices stored as integers in piastres, every operation in a transaction
- `win32` FFI for raw printing, `excel` for import and export, `crypto` for PIN hashing
- Egypt time handled by a single `AppClock`

## Project structure

```
lib/
  core/     printing, security, services, theme, time, utils, widgets
  data/     Drift database, tables, DAOs, Excel service
  features/ cashier, admin shell, products, inventory, suppliers, reports, settings
pharma installer/   Inno Setup script, icon, VC++ redistributable, built setup exe
test/               unit and acceptance tests
```

## Run it

```powershell
flutter pub get
dart run build_runner build
flutter run -d windows
flutter test
```

The default admin PIN is `1234` and can be changed from settings.

## Build and install

`pharma installer/pharma_cachir.iss` builds a single setup exe with Inno Setup and bundles the VC++ redistributable. A built `PharmaPOSSetup.exe` is already in `pharma installer/output/`.

## Tests

The acceptance criteria (barcode add, FIFO deduction, partial receiving, credit balance, prescription search, shift recovery, Excel round trip) each have a test under `test/`.

## Author

Built by [Mohamed Elrefaey](https://github.com/Mohamed-Elrefaey), Flutter developer.
[LinkedIn](https://www.linkedin.com/in/mohamed-elrefaey-flutter/) · [Portfolio](https://mohamedelrefaey.surge.sh)
