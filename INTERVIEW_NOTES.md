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

## Add-book flow (Step 2)
```
Home FAB → ScannerScreen ──(live camera or "Pick from gallery")──> raw EAN-13
  → Isbn.normalize()  (checksum; rejects non-book barcodes; ISBN-10 → ISBN-13)
  → BookRepository.isbnExists()?  yes → snackbar "already in library", keep scanning
  → BookLookupService.lookup()   Google Books → Open Library (fills gaps)
  → ConfirmBookScreen (all fields editable; page count required + highlighted if missing)
  → BookRepository.insert() → pop back to Home → Home reloads
"Enter manually" skips straight to ConfirmBookScreen with empty fields.
```
- Lookup result is `found | notFound | offline` so the UI can say *why* fields are empty.
  "offline" = both HTTP calls failed at the network level (SocketException / timeout / ClientException).
- Open Library is also called when Google *did* find the book but lacks page count/cover/author (common).
- Google cover URLs come back as `http://` → rewritten to `https://` (Android blocks cleartext HTTP by default).
- `services/isbn.dart` and `book_lookup_service.dart` are pure Dart and unit-tested; HTTP is faked with
  `package:http/testing.dart`'s `MockClient` (≈ Python `responses`/`requests-mock`).

### Search by title (added after Step 2)
- Add book screen has "Search by title" → `TitleSearchScreen`: Open Library `search.json?q=<text>` (cover, title, author, year).
  Tap a hit → `ConfirmBookScreen` prefilled (title, author, median page count, cover). "Can't find it? Enter manually" is always shown.
- Also offered in the "ISBN not found" banner on the confirm screen; the scanned ISBN is **kept** and only the other fields are filled.
- Why `q=` not `title=`: `title=` ranks oddly (obscure editions first, and "metamorphosis kafka" finds nothing); `q=` matches title+author and ranks by popularity.
- Search hits carry no ISBN (a work has many editions), so ISBN stays empty unless it came from a scan; duplicates are then only caught by ISBN, not title.
- Typing is debounced (600 ms, ≥3 chars) and stale replies are dropped via an increasing request id (like ignoring an old asyncio task's result).

## Snap-a-page flow (Step 3)
```
BookDetail "Snap page" (camera) / "Pick from gallery"
  → image_picker returns a temp file path
  → SnapConfirmScreen: OcrService.read(path)  (ML Kit, on-device, Latin)
  → deletePickedImage(path)  ← immediately after OCR, before the user even saves
  → PageNumberDetector.detect(lines, lastPage, totalPages) → pre-fill or empty+focus
  → Save: SessionRepository.insertAndUpdateProgress(...)  (one transaction)
```
**Page-number detection** (`services/page_number_detector.dart`, pure Dart, 13 unit tests):
1. Sort OCR lines top→bottom. "Edge" = first/last line, or within the top/bottom 12% of the **text area**.
2. Candidate = edge line that is just a number (`142`, `— 142 —`, `142.`) or a short running head (≤6 words)
   starting/ending with one (`142  THE HOBBIT`). `Chapter 12`-style endings are skipped.
3. Plausible = 1..totalPages (kills years like 1984 and ISBN fragments).
4. Pick the smallest plausible in (lastPage, lastPage+80]; else the plausible one nearest lastPage
   (handles going back). None → empty field, focused.
- Why text area, not the whole image (small deviation from SPEC wording): phone photos include the table/facing page,
  so the printed page rarely fills the frame; the text area tracks the actual page.
- Input is a plain `OcrLine(text, top, bottom)` class, not ML Kit types, so tests use fake OCR without a device
  (≈ testing a pure function with hand-written fixtures in pytest).
- `pageText` stored = lines with whitespace collapsed, capped at 3000 chars (bounds DB size and the Day 2 prompt).
- Debug panel (`kDebugMode` only) shows lastPage/totalPages, picked value, every candidate with its line, and all
  OCR lines with y-coordinates, so a failed detection can be reported precisely.

## Book detail screen (Step 4)
- Shows cover/title/progress, big "Snap page" (+ gallery), a "Recaps coming soon" card (Day 2 fills it), and session history
  (`SessionRepository.forBook`, newest first: page, "Today 14:05"-style date, note).
- Overflow menu (⋮): **Mark as finished / reading**, **Edit page count**, **Delete book**.
  - Finishing only flips `status`; `currentPage` is kept, so "Mark as reading" returns you to your real page.
    `Book.progress` returns 1.0 for finished books so the bar is full (people rarely snap the last page).
  - Page count can't go below the current page (would make progress > 100%), max 9999 (same as the add screen).
  - Delete asks for confirmation (shows how many sessions go with it); SQLite `ON DELETE CASCADE` removes sessions + recap. Screen pops; Home reloads because it `await`s the push.
- Dates formatted by hand (≈10 lines) instead of adding the `intl` package.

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
| No Google Books API key (decided: keyless Google + Open Library) | Spec has no key; Open Library fallback works; nothing to configure for friends | Google's keyless daily quota is shared by everyone and was already exhausted (HTTP 429) during testing, so in practice Open Library answers most lookups. **Upgrade path if lookups start failing:** a free Google Books API key restricted (in Google Cloud Console) to Android apps with package `com.rohanbabbar.pagesnap` + our signing-cert SHA-1, sent as `&key=…`. It ships inside the APK, so restriction is what stops abuse; it is not a secret like the Anthropic key |
| Scanner awaits the confirm screen then pops itself (not `pushReplacement`) | Home does `await push(Scanner)` then reloads; `pushReplacement` completes that await when Confirm *opens*, so Home reloaded before the save | Slightly more code than `pushReplacement` |
| Delete the photo right after OCR (not only on save) | Also covers the user backing out; nothing needs the image after OCR | If the user wants to retry they must re-snap (fine) |
| No `maxWidth`/`maxHeight` on `pickImage` | Resizing makes image_picker keep an extra full-size copy we can't see (found by inspecting the app cache). ML Kit downsamples internally anyway | Slightly slower OCR on huge photos |
| Page lower than last time is allowed (hint, not error) | Re-reading / jumping back is legitimate | A misread low number could slip through; the hint makes it visible |
| `minSdk = 24` (Android 7.0) | Highest requirement among plugins (`image_picker_android`) | Excludes very old phones (negligible) |

## Dev/test setup
- Testing on an Android **emulator** (Pixel 9, Android 17 / API 37, arm64 Google Play image), not a physical phone.
- Create: `avdmanager create avd -n Pixel_9_API_37 -d pixel_9 -k "system-images;android-37.0;google_apis_playstore;arm64-v8a"`. Run: `flutter emulators --launch Pixel_9_API_37` then `flutter run`.
- Test photos: dragging a file onto the emulator puts it in `Download/`, which the Android photo picker does **not** show.
  Instead: convert HEIC → JPG on the Mac (`sips -s format jpeg in.HEIC --out out.jpg`), `adb push out.jpg /sdcard/Pictures/`,
  then trigger a media scan (`adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/out.jpg`).
- Generated EAN-13 test barcodes live in `test_assets/`. Verified with a real iPhone photo of a Penguin back cover (ISBN 9789815204230).

- Git remote uses SSH (`git@github.com:RohanBabbar/dogear.git`, ed25519 key) because the `gh` CLI wasn't usable.
- `.gitignore` blocks secrets/signing: `*.jks`, `*.keystore`, `key.properties`, `.env*` (except `.env.example`), `.dev.vars` (Cloudflare Worker secrets, Day 2), `secrets.*`, `google-services.json`. The Anthropic key will only ever be a Worker secret, never in the repo or APK.

## Problems hit & fixes
- **Flutter not installed on dev machine** → installed via `brew install --cask flutter` and `android-studio`. First download failed with `curl: (56) Connection reset by peer`; a plain retry worked.
- **`flutter doctor`: cmdline-tools missing** even after the Android Studio wizard. Installed it headlessly: `brew install --cask android-commandlinetools`, then `sdkmanager --sdk_root=~/Library/Android/sdk "cmdline-tools;latest"`. That sdkmanager needs Java; pointed `JAVA_HOME` at the JDK bundled inside Android Studio (`Android Studio.app/Contents/jbr/Contents/Home`) instead of installing a second JDK.
- **`package:flutter/material.dart` deprecated** (Flutter 3.47+): Material moved to the separate `material_ui` package. Import `package:material_ui/material_ui.dart` everywhere.
- **INTERNET permission missing in release builds**: Flutter only auto-adds it to the *debug* manifest. Declared it in `android/app/src/main/AndroidManifest.xml` or friends' release APKs would silently fail the book lookup.
- **Release build failed in R8**: `Missing class com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions` (+ Japanese/Korean/Devanagari).
  The OCR plugin references optional language models we don't bundle. Fix: `-dontwarn` rules in `android/app/proguard-rules.pro`,
  wired into the release build type. (Bundling those models instead would add many MB for no benefit.)
- **Verified debug-only code is stripped from release**: `kDebugMode` is a compile-time constant, so `if (kDebugMode)` branches are
  removed by the compiler. Checked by running `strings` on `libapp.so` from the release APK: "Debug: add sample books" is absent.
- **Google Books HTTP 429** "Quota exceeded … Queries per day" without an API key. Non-200 is treated as "no result" → Open Library fallback.
- **Emulator lost DNS** (`ping: unknown host`), which made the app correctly show "No internet". Fix: restart emulator with
  `emulator -avd Pixel_9_API_37 -dns-server 8.8.8.8,1.1.1.1`.
- **Home didn't show a newly added book** until restart: see `pushReplacement` row above.
- Covers showed an empty box while loading on slow networks → `Image.network(frameBuilder: …)` shows the title placeholder until loaded.
- Gallery picks: `image_picker` returns a temp *copy*; we delete it after decoding (never keep photos). Original in gallery untouched.
- **Photos left in app cache** (found by listing `cache/` via `adb shell run-as`): (a) image_picker copies gallery picks into
  `cache/<uuid>/` folders, so deleting the file left empty folders; (b) with `maxWidth` set it returns a *scaled* copy and keeps
  the full-size original. Fix: `services/temp_image.dart → deletePickedImage()` deletes the file and its UUID folder; no resize.
  Verified the cache is empty after save, after backing out, and after barcode picks.
- **Camera permission**: we declare CAMERA (needed by the barcode scanner), and Android then requires it for the camera intent
  too. image_picker requests it itself; on "Don't allow" we show "Couldn't open the camera. Try Pick from gallery".
- **Generating OCR test pages without PIL**: rendered fake book pages with a small Swift/AppKit script (text + header/footer page
  numbers + years/chapter refs in the body); saved in `test_assets/page_*.jpg`.
- **Gotcha when checking release strings**: Dart AOT stores strings containing non-Latin-1 characters (e.g. `…`) as UTF-16, so
  `strings | grep` misses them. Always compare against an ASCII control string from the same screen.
- **Real iPhone photos "failed"** (investigated with a temporary debug-only logcat dump of OCR geometry + all barcode formats):
  - EXIF orientation: iPhone photos are stored sideways with `Orientation = 6`; ML Kit's `InputImage.fromFilePath` and
    mobile_scanner's `analyzeImage` both honour it (text read upright, y-coords span the upright 5712-px height). Not the bug.
  - HEIC: the original `.HEIC` decodes fine on Android (API 28+) and gives the same result as the JPG. Not the bug.
  - Resize: already removed in Step 3 (and the barcode path never resized). Not the bug.
  - **Barcode**: decoded correctly (`ean13:9788172345136`). The *lookup* failed: the Indian reprint isn't in Open Library and
    Google was rate-limited. App already fell back to the form with ISBN pre-filled; the banner now says
    "Scanned ISBN …, but it isn't in the online book databases" so it no longer looks like a scan failure.
  - **Page number**: OCR read the serif "117" as `II7`. Fix: `_asNumber()` maps `I l |`→1 and `O o`→0 inside 1–4-char tokens
    **only if the token already contains a real digit**, so the word "I" never becomes page 1. 4 new unit tests (28 total).
  - Two-page spread with a hand (p. 66) already worked: the number was the bottom-most line.
  - Debug panel now shows each line's x position (which page of a spread it came from).
- Known minor: a cancelled *camera* snap leaves a **0-byte** placeholder file in `cache/` (image_picker pre-creates the target
  file for the camera app and never returns its path on cancel). No photo data; Android may clear app cache anyway. A startup
  sweep would need `path_provider`; not worth a dependency for v1.
