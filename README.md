# TCC Cylinder Locator (POC)

Android app (Flutter) for Travancore Cochin Chemicals: photograph a stack of yellow cylinders, read every cylinder ID painted on the end caps, count them, save their positions, find a cylinder later, and verify the cylinders picked for a release order.

OCR is Google ML Kit text recognition: **on the phone, works offline**. Data is one local JSON file.

## What works
| Screen | What it does |
|---|---|
| **Scan** | Enter the godown slot (e.g. `A-01`), take a photo or pick one. The app reads IDs at 4 angles (caps can be upside down), shows the count and a box + ID on each cylinder, with row/column (row 1 = top, col 1 = left). Tap a box to fix/delete it, tap the photo to add a missed ID. **Save stack** stores it with the photo. |
| **Find** | Type an ID (`G.C-1841-54`, `gc184154` or just `1841-54`). Shows slot, row, column, status and the photo with that cylinder highlighted. If not found, "did you mean" IDs that are 1 character off. |
| **Orders** | New order: name (e.g. `Chennai`) + paste IDs one per line. Shows where each one is. **Verify by photo**: ✅ matched / ❌ missing for each order ID, plus wrong cylinders in the photo. When all match: **Order Verified** → tap to mark the cylinders released. |
| **Records** | All stacks and cylinders, filter by ID/slot, hide released. ⋮ menu: Export JSON (share), Import JSON, Clear all (with confirm), **Test OCR on sample photos**. |

Cylinder ID format: `G.C-` + 3-4 digits + `-` + 2 digits. Defined in one place: `lib/core/id_config.dart`.

## How to test on a phone (5 steps)
1. Install the APK (from the GitHub Release, or `build\app\outputs\flutter-apk\app-release.apk`); allow "install unknown apps".
2. Records → ⋮ → **Test OCR on sample photos** → Run. Compare found IDs with the expected list.
3. Scan: slot `A-01` → Take photo of a stack (front-on, caps filling the frame) → check the count and boxes → Save.
4. Find: type one of the IDs → check slot/row/column and the highlighted photo.
5. Orders: New order with 2-3 IDs from that stack → Verify by photo → expect ✅ for each and "Order Verified".

## Build it yourself (Windows, no admin)
The toolchain is inside the project in `.tools\` (git-ignored). See DECISIONS.md.
```powershell
. .\scripts\env.ps1
flutter analyze
flutter test
flutter build apk --release
```
CI: `.github/workflows/android-release.yml` builds the release APK on every push to `main` and attaches it to a GitHub Release.

## Code map
- `lib/core/` – pure Dart, unit tested: ID parsing (`id_parser.dart`, `id_config.dart`), rotation mapping (`geometry.dart`), duplicate merging (`detection.dart`), rows/columns (`layout.dart`), order checking (`order_verifier.dart`).
- `lib/services/ocr_service.dart` – ML Kit + 4-angle reading.
- `lib/data/` – `CylinderRepository` interface + `JsonCylinderRepository`. Swap in a .NET Web API implementation later.
- `lib/screens/` – the 4 screens + sample OCR test screen.
- `test/` – unit + widget tests (`flutter test`).

## Known limits
- OCR accuracy can only be measured on a real Android phone (ML Kit doesn't run on Windows). See "OCR results" below.
- Small, worn or glare-covered text may be missed: take photos closer / front-on, avoid flash glare. Use "tap to add" for misses.
- Confusable digits (1/7, 5/6/8, 0/8) can be misread. Always glance at the IDs before saving; Find and order verification help with 1-character mistakes.
- Rows/columns assume a front-on photo; perspective shots can mix up rows.
- Photos are not included in the JSON export.
- Release APK is signed with the debug key (POC only). Android only; iOS later.
- Reading at 4 angles takes a few seconds per photo on mid-range phones.

## Build status (home laptop, 03-12-2026)
- `flutter analyze`: no issues. `flutter test`: 29/29 pass.
- **Debug APK builds**: `build\app\outputs\flutter-apk\app-debug.apk` (~195 MB, all CPU types, debug mode: slower than release).
- **Release APK can't be built on this laptop**: Windows **Smart App Control** blocks Flutter's unsigned `gen_snapshot.exe` (needed for release builds). The release APK comes from GitHub Actions once the repo is on GitHub. Turning Smart App Control off would fix it locally, but Windows can't turn it back on without a reinstall, so I left it alone.
- R8 (release shrinker) passes with the ML Kit rules in `android/app/proguard-rules.pro`.

## OCR results
_Not measured yet: no Android phone or emulator was connected to the build laptop. To measure: connect a phone with USB debugging, then run
`flutter test integration_test/ocr_samples_test.dart -d <device-id>` (prints a report), or install the APK and use Records → ⋮ → Test OCR on sample photos._
