# Decisions log

Small decisions made while building the POC. Change any of them if they don't fit.

## Tooling
- **Toolchain lives inside the project** in `.tools\` (git-ignored): Flutter 3.50.1 stable, Temurin JDK 17, Android command-line tools + SDK. Pub and Gradle caches (`PUB_CACHE`, `GRADLE_USER_HOME`, `ANDROID_USER_HOME`) also point into `.tools\`. Load it with `. .\scripts\env.ps1`. Reason: work only inside the project folder, no admin rights.
- Flutter/Dart still write small settings and analyzer cache files in the Windows user profile, which can't be redirected: `%APPDATA%\.flutter_settings`, `.flutter_tool_state`, `.dart-tool`, `%LOCALAPPDATA%\.dartServer`, `%LOCALAPPDATA%\Dart`. Analytics are turned off. Safe to delete when the toolchain is removed.
- **Git identity** for this repo is set locally: `Afin <5626750+afinsunny@users.noreply.github.com>` (GitHub no-reply address, so your real email is never in public commits).
- Flutter 3.50 template uses `package:material_ui` (Material moved out of the core `flutter` package). The app imports that.

## ID format and OCR
- The ID pattern lives in **one file**: `lib/core/id_config.dart`. Default accepts `G.C-` + 3-4 digits + `-` + 2 digits and normalises to `G.C-1841-54`.
- The pattern is tolerant: dot/space/dash optional, `6` accepted for `G`, and letters OCR confuses with digits (O/Q/D→0, I/L/|→1, S→5, B→8, Z→2) are fixed **only inside the digit part**. At least 3 real digits are required so random words don't become IDs.
- `T.W-…`, `T.D-…`, `T.DUE-…`, `TCC` never match because they don't start with `G C`.
- **Rotation**: each photo is read 4 times (0/90/180/270°). Boxes are mapped back to the original photo. Duplicates (same ID, or overlapping boxes) are merged, keeping the most confident read.
- Photos are normalised before OCR: EXIF rotation applied, longest side capped at 3000 px, re-saved as JPEG. The saved stack photo is this normalised copy, so boxes always line up.
- **Find typeahead**: matches the typed text anywhere in the ID after removing case, dots, dashes and spaces (`55-2` → `552`). IDs that start with it (with or without `GC`) are listed first; max 50 suggestions. Enter/search opens an exact match, or the only suggestion. "Did you mean" (1 character off) shows only when nothing contains the text.
- Confusable digits that are real digits (1↔7, 5↔6↔8, 0↔8) can't be fixed by rules. Instead: the user can edit any ID, Find shows "did you mean" (1 character off), and order verification flags "might be" near matches.

## Rows and columns
- Row/column comes from the text box centres: sorted by Y, a new row starts when the gap is > 2× the median text height; within a row, sorted by X. Row 1 = top, column 1 = left. Factor is a parameter in `lib/core/layout.dart`.
- Limits: assumes the photo is taken roughly front-on. Strong perspective (a stack going into the distance) gives wrong rows. Missing IDs (unread caps) are not counted as gaps.

## Data
- One JSON file `tcc_data.json` in the app documents folder; photos in `photos/`. All access goes through `CylinderRepository` (`lib/data/cylinder_repository.dart`); `JsonCylinderRepository` is the only implementation. A .NET Web API version can implement the same interface.
- Writes go to a temp file then rename (no half-written file after a crash).
- **Godowns (03-12-2026)**: every scan has a `godown` (free text with suggestions, default `Godown 1`). A slot is godown + slot name (both compared case-insensitively, trimmed), so `A-01` in Godown 1 and Godown 2 are different slots. JSON written before this has no `godown`: it is read as `Godown 1` (schemaVersion 2).
- **Every scan is kept as history (03-12-2026)** — this REVERSES the earlier "re-scanning a slot replaces the old stack" and "saving removes the IDs from other stacks" rules. Now: the **newest scan of a slot** says what is in that slot; a cylinder's **current place** is the newest of those latest scans that contains it. Find, Orders and the Scan duplicate check use the current place. Old scans are never edited (except released status, below). Logic: `lib/core/inventory.dart`.
- Deleting a scan in Records deletes only that scan + photo; if it was the latest, the previous scan of that slot becomes current again.
- **Duplicates on Scan**: a 2nd read of the same ID in one photo is never saved; an ID whose current place is ANOTHER slot is not saved unless the user switches on "Move here" (then this newer scan becomes its current place). Re-scanning the same slot is not a duplicate. Duplicates are shown (orange box + `DUPLICATE`, count chip, list with where the other one is) instead of being silently dropped.
- Released status is set on the cylinder in every scan that holds that ID (so history shows it too). A newer scan of the slot that still sees the cylinder makes it `stored` again; one that doesn't see it means it is no longer anywhere.
- Export shares the JSON (no photos). Import **replaces** all data after a confirm; a broken file is rejected and current data is kept.

## Release orders
- IDs are pasted one per line (commas/semicolons also work); `1841-54` without `G.C-` is accepted. Lines that are not IDs are skipped with a message; duplicates are removed.
- Verification: order ID ✅ if read in the photo, ❌ if not; IDs in the photo that are not in the order are listed as **wrong cylinders**. "Order Verified" only when nothing is missing AND nothing is wrong.
- When verified, the user taps **"Mark cylinders as released"** (one tap) rather than it happening automatically, because the user may still fix OCR mistakes on the same screen.

## Android
- `minSdk` = Flutter default 24 (ML Kit needs 21+). Target/compile SDK 36.
- **No CAMERA permission in the manifest on purpose**: `image_picker` uses the system camera app. Declaring CAMERA without asking for it at runtime would make the camera intent crash.
- Release APK is signed with the debug key (POC only). Needs a real keystore before distribution.
- R8 needs `-dontwarn` rules for the non-Latin ML Kit recognizers the plugin references but we don't bundle (`android/app/proguard-rules.pro`).
- The new Android command-line tools (v24, "Android CLI") use `/` package paths (`ndk/28.2.13676358`) and Gradle's auto-install of the NDK failed, so `platforms/android-36`, `build-tools/36.0.0` and `ndk/28.2.13676358` are installed up front with `sdkmanager`.
- **Release builds happen in CI only.** Windows Smart App Control on the home laptop blocks Flutter's unsigned `gen_snapshot.exe`. I did not change that security setting (turning it off can't be undone without reinstalling Windows). Debug APKs build fine locally.
- The two test photos are bundled as assets (~230 KB) for the "Test OCR on sample photos" screen (Records → ⋮ menu).

## CI
- `.github/workflows/android-release.yml`: on push to `main` → analyze, test, build release APK, create GitHub Release tagged `build-<run number>` with the APK attached. Live: pushes go to github.com/afinsunny/tcc-cylinder-locator.

- **CI uses JDK 21 (2026-12-07).** The release build failed in Android lint (`lintVitalAnalyzeRelease` on `image_picker_android`) with `NoSuchMethodError: List.removeLast()`, a Java 21 API. Current Android lint tooling needs JDK 21, so the workflow now sets up Temurin 21.
