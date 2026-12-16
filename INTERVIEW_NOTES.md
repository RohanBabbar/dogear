# PageSnap — Interview Notes

Written for someone who knows Python but not Dart/Kotlin. Updated after each build step.

## Dart/Flutter in Python terms (quick map)
- `pubspec.yaml` ≈ `requirements.txt` + `pyproject.toml`. `flutter pub add x` ≈ `pip install x` + pin.
- A Dart `class` with `final` fields ≈ a frozen `@dataclass`.
- `Future<T>` + `async/await` ≈ Python `asyncio` coroutines.
- A Flutter "widget" is a UI component (not the Android home-screen widget). `StatefulWidget` + `setState()` ≈ "update this variable, then re-render".
- `android/` is a normal Gradle Android project that Flutter generates; we only touch it for config (permissions, minSdk, package id).

## Architecture
```
lib/
  models/     plain data classes (Book, Session, Recap) + toMap/fromMap for SQLite
  data/       database setup + repositories (all SQL lives here)
  services/   things with no UI: barcode, OCR, book lookup (HTTP), page-number detection
  screens/    one file per screen
  widgets/    small reusable UI pieces
```
No state-management library: each screen loads what it needs from a repository and calls `setState`. With ~5 screens this is simpler than Provider/Riverpod/Bloc and easy to read.

## Data model & storage (Step 1)
- One SQLite file `pagesnap.db`, opened once in `main()` (`AppDatabase.open()`), shared by repositories.
- Tables: `books`, `sessions`, `recaps` (created now, used Day 2 → no migration), `app_meta` (key/value; holds `device_id`).
- Models (`lib/models/`) are immutable classes with `toMap()` / `fromMap()`, the Dart equivalent of
  `dataclasses.asdict()` + `Cls(**row)`. Columns are snake_case, Dart fields camelCase.
- Dates stored as epoch milliseconds (SQLite has no date type; ints sort correctly).
- `PRAGMA foreign_keys = ON` in `onConfigure`: SQLite ignores `ON DELETE CASCADE` without it, per connection.
  So deleting a book removes its sessions + recap automatically.
- `isbn TEXT UNIQUE`: DB-level guard against duplicates; SQLite allows multiple NULLs, so manual books without ISBN are fine.
  The repository pre-checks to throw a friendly `DuplicateIsbnException`.
- Saving a session and updating `books.current_page` happen in **one transaction** (`insertAndUpdateProgress`),
  so progress can never disagree with history.
- Device id: UUID v4 inserted with `INSERT OR IGNORE` on every launch → generated once, never overwritten.
- Home list order: reading before finished, then latest activity (last session time, else date added), done in SQL.

## Data flow (UI)
Screen `initState()` → repository async call → `setState()` with the result → `build()` re-renders.
After a screen pushes another (e.g. Add book) it awaits the result and reloads. No global state.

## Key decisions & trade-offs

| Decision | Why | Trade-off |
|---|---|---|
| `mobile_scanner` for barcodes (spec allowed it) | Gives a live camera viewfinder that auto-detects; uses Google ML Kit underneath | Bigger dependency than raw ML Kit, but saves writing our own camera preview |
| `google_mlkit_text_recognition` for OCR | On-device, offline, free, returns text blocks *with bounding boxes* (needed to find numbers near top/bottom of page) | Adds ~MBs to APK; Latin script model is enough |
| `image_picker` for the page photo | Uses the system camera app: zero camera UI code | Less control (no live overlay), fine for v1 |
| `sqflite` (raw SQL) over `drift` | No code generation step, SQL is readable, 3 small tables | Manual `toMap/fromMap`; no compile-time query checking |
| Device UUID stored in SQLite (`app_meta` table) | Avoids an extra package (`shared_preferences`) | — |
| "Pick from gallery" next to every camera action (barcode + page snap) | Development happens on an emulator (developer has an iPhone); dragging a test photo onto the emulator puts it in the gallery. Barcode-from-file uses `MobileScannerController.analyzeImage(path)`, page photos go through the same OCR path either way | One extra button per screen; also genuinely useful for real users (photo taken earlier) |
| Cover shown via `Image.network` with text placeholder fallback | Zero extra code/storage; offline or missing covers still look fine | Fetches cover images from Google/Open Library (part of book lookup). **Day 2 note:** the home-screen widget is native Android and can't load a URL itself; will need to download the cover to a local file then |
| Debug-only "add sample books" button (`kDebugMode`) | Lets the Home screen be tested before Add book exists | Compiled out of release builds |
| `minSdk = 24` (Android 7.0) | Highest requirement among plugins (`image_picker_android`) | Excludes very old phones (negligible) |

## Dev/test setup
- Testing on an Android **emulator** (Pixel 9, Android 17 / API 37, arm64 Google Play image), not a physical phone.
- Create: `avdmanager create avd -n Pixel_9_API_37 -d pixel_9 -k "system-images;android-37.0;google_apis_playstore;arm64-v8a"`. Run: `flutter emulators --launch Pixel_9_API_37` then `flutter run`.
- Test photos: drag an image file onto the emulator window → it lands in Downloads/gallery → use "Pick from gallery".

## Problems hit & fixes
- **Flutter not installed on dev machine** → installed via `brew install --cask flutter` and `android-studio`. First download failed with `curl: (56) Connection reset by peer`; a plain retry worked.
- **`flutter doctor`: cmdline-tools missing** even after the Android Studio wizard. Installed it headlessly: `brew install --cask android-commandlinetools`, then `sdkmanager --sdk_root=~/Library/Android/sdk "cmdline-tools;latest"`. That sdkmanager needs Java; pointed `JAVA_HOME` at the JDK bundled inside Android Studio (`Android Studio.app/Contents/jbr/Contents/Home`) instead of installing a second JDK.
- **`package:flutter/material.dart` deprecated** (Flutter 3.47+): Material moved to the separate `material_ui` package. Import `package:material_ui/material_ui.dart` everywhere.
- **INTERNET permission missing in release builds**: Flutter only auto-adds it to the *debug* manifest. Declared it in `android/app/src/main/AndroidManifest.xml` or friends' release APKs would silently fail the book lookup.
