# PageSnap — Interview Notes

Written for someone who knows Python but not Dart/Kotlin. Updated after each build step.

## Final summary (read this first)

### What the app does
PageSnap is an Android app (built in Flutter) for people reading paper books. Scan a book's barcode, or search by title, to add it.
When you stop reading, snap a photo of the page. The app reads the page number from the photo on the device, saves your progress,
and keeps the last sentence or two you read. A home-screen widget shows your current book: its cover, progress bar, "p. X / Y", and
**where you left off**. Tapping the widget opens that book. It's free, has no account, works offline except for the book lookup,
and never keeps the photos. It's sent to friends as a signed APK.

### Architecture (one screen of it)
```
Flutter app (Dart)                                         Android (Kotlin/XML)
 screens/   Home · Scanner · TitleSearch · ConfirmBook ·    PageSnapWidgetProvider.kt
            BookDetail · SnapConfirm   (plain setState)       reads 7 strings → RemoteViews
 services/  isbn · book_lookup (Google Books → Open Library)   (cover, title, bar, pages,
            ocr_service (ML Kit) → page_columns (spreads)       left-off, note) + tap intent
            → page_number_detector → left_off (snippet)            ▲
            cover_cache · library_changed → home_widget_service ───┘ SharedPreferences
 data/      SQLite (sqflite): books, sessions (+device id); repositories hold all SQL
```
- **Snap flow:** photo → ML Kit OCR on the device (lines and words with positions) → photo deleted → split a two-page spread into
  columns and keep the column with the page number → detect the page number → save the session and the book's progress in one
  transaction → `LibraryChanged.notify()` → Home and the widget refresh.
- **The pure logic is pure Dart and needs no device** (ISBN, lookup, page number, columns, left-off), so the **61 unit tests** run
  on plain fake OCR data, plus real OCR output saved from two real photos as fixtures.
- `worker/` is a Cloudflare Worker for AI recaps. It was built and then shelved; it's kept for the upgrade path.

### Key decisions
| Decision | Why |
|---|---|
| **Flutter** (not native Kotlin) | One fast-to-write codebase with a good camera, ML Kit and SQLite plugin ecosystem. It also keeps an iOS version possible (the developer has an iPhone). The only native code is the widget, because a home-screen widget is drawn by the launcher and Flutter can't run there. |
| **On-device OCR (ML Kit)**, not a cloud API | It's free, offline, fast and private: page photos never leave the phone and are deleted right after OCR. Its output includes word and line **positions**, which made page-number detection and the column fix possible. |
| **Dropped AI recaps (cost)** | The Anthropic-backed Worker was built, deployed and rate-limited, but a free app for friends shouldn't have a per-use bill. It was replaced by an on-device "Where you left off" snippet: the last 1–2 cleaned-up sentences plus your note, with no network. The Worker and its KV store were then deleted from Cloudflare, and the code stays in `worker/`. Upgrade path: Gemini's free tier. (On that tier Google may use the text to improve its products, so it needs a notice to users.) |
| **Column fix for two-page spreads** | OCR reads straight across both pages and interleaves them. The app finds the gutter as a slanted gap that no word crosses (word boxes, slopes up to ±0.2, at least 0.6 line heights wide), splits merged lines at it, and keeps the column with the detected page number. If the result still looks garbled, it shows your note or "p. X" instead of nonsense. |
| SQLite + plain `setState`, no state library | It's 2 tables and 6 screens, and stays readable. A single `LibraryChanged` notifier keeps Home and the widget in sync. |
| Keyless Google Books → Open Library, plus title search | There's no key to ship or leak. Open Library covers what Google's shared keyless quota misses. |
| Release key kept outside the repo, arm64 split APK | The key is the app's identity for updates. The arm64 APK is 37 MB versus 96 MB for the all-in-one, and always shipping the same kind keeps version codes consistent. |

### Hardest bugs
1. **Spreads read as one page.** The text came out as "…covered in the she might come into his room appreciated her playing…".
   Block x positions alone weren't enough because ML Kit sometimes merges a line across both pages, so the fix uses word boxes
   and a slanted gutter. The first gutter threshold (1.5 line heights) rejected the real photos, whose gutters measured 1.01 and
   1.13 line heights. They were measured by dumping real OCR geometry to JSON fixtures, and a test checks the lower threshold
   still catches the bug.
2. **A serif "117" read as `II7`.** The fix maps I/l/| → 1 only in short tokens that already contain a real digit, so the word "I"
   never becomes page 1.
3. **The widget can't load a URL or run Flutter.** Covers are cached to local files (`CoverCache`) and decoded downsampled
   in Kotlin, because a too-large bitmap makes the widget update fail silently. Dark mode uses `values-night` colours.
   Widget taps after `force-stop` do nothing, which is an emulator testing artifact (use `am kill`).
4. **Release-only failures:** a missing INTERNET permission (Flutter adds it only to debug builds), and R8 failing on ML Kit's
   optional language classes. Both were caught by running the exact release APK, and the debug features were proven stripped
   with `strings`.
5. **image_picker leaving photo copies** in the app cache. Fixed by deleting the copy and its folder, and by not resizing,
   because resizing keeps a hidden full-size original.
6. **Process:** a second AI coding session edited the same files and reinstalled the same emulator app at the same time. The
   damage was diagnosed from logcat install/uninstall timestamps and file changes, then the work was stopped until only one
   session was running. Lesson: one agent per working copy, and commit often.

### What I'd do next
1. **Test on real phones** (several brands and Android versions): camera intents, widget sizes on different launchers, and battery.
2. **Play Store internal testing track** instead of sending APKs: no "unknown apps" or Play Protect warnings, and automatic updates.
   That needs a privacy policy, and Play App Signing would then hold the key.
3. **Smarter recaps, opt-in:** Gemini free tier (or a paid model with a per-user cap) behind the existing Worker, with a clear notice
   about what text is sent. Keep the on-device snippet as the offline fallback.
4. **Better OCR on hard photos:** let the user tap which page of a spread they're on, and show the snippet for confirmation before saving.
5. **Small wins:** a widget per book (choose the book when adding the widget), reading stats (pages a day, streaks),
   export and backup of the SQLite file, and a startup sweep for the 0-byte camera temp file.
6. **Engineering:** integration tests in CI on an emulator, a crash reporter, and an iOS build with a WidgetKit widget.

## Dart/Flutter in Python terms (quick map)
- `pubspec.yaml` ≈ `requirements.txt` + `pyproject.toml`. `flutter pub add x` ≈ `pip install x` + pin.
- A Dart `class` with `final` fields ≈ a frozen `@dataclass`.
- `Future<T>` + `async/await` ≈ Python `asyncio` coroutines.
- A Flutter "widget" is a UI component (not the Android home-screen widget). `StatefulWidget` + `setState()` ≈ "update this variable, then re-render".
- `android/` is a normal Gradle Android project that Flutter generates; we only touch it for config (permissions, minSdk, package id).

## Architecture
```
lib/
  models/     plain data classes (Book, Session; Recap unused since recaps were dropped) + toMap/fromMap for SQLite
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
- Shows cover/title/progress, big "Snap page" (+ gallery), a "Where you left off" card (was "Recaps coming soon" until Day 2), and session history
  (`SessionRepository.forBook`, newest first: page, "Today 14:05"-style date, note).
- Overflow menu (⋮): **Mark as finished / reading**, **Edit page count**, **Delete book**.
  - Finishing only flips `status`; `currentPage` is kept, so "Mark as reading" returns you to your real page.
    `Book.progress` returns 1.0 for finished books so the bar is full (people rarely snap the last page).
  - Page count can't go below the current page (would make progress > 100%), max 9999 (same as the add screen).
  - Delete asks for confirmation (shows how many sessions go with it); SQLite `ON DELETE CASCADE` removes sessions + recap. Screen pops; Home reloads because it `await`s the push.
- Dates formatted by hand (≈10 lines) instead of adding the `intl` package.

## One-tap snap from Home
- Each Home row has camera + gallery buttons: Home → camera (or gallery) → Save progress, skipping Book detail (the most common action is now 1 tap).
- **One flow, two entry points:** `lib/screens/snap_flow.dart` (`SnapFlow.run(context, bookId, source)`) is the old Book detail
  code moved out unchanged in behaviour: photo → `SnapConfirmScreen` (OCR, page, note, save) → "Progress saved". Book detail's
  buttons and the Home button both call it; callers just reload when it returns `true`. Saving still calls `LibraryChanged`,
  so the widget and Home refresh exactly as before.
- **Right book:** the button passes the book *id*, and the flow re-reads the book from SQLite after the photo, so a list row
  that is out of date (changed via the widget meanwhile) can't save against old page numbers; a book deleted meanwhile gets a
  message instead (and the photo is deleted). A double tap can't open two cameras (one flow at a time).
- **Gallery next to the camera (standing rule):** each row has two stacked icon buttons, camera (tinted, main action) and
  gallery (plain icon), both one tap into the same flow. Stacked rather than side by side so the title keeps its width.
  If the camera can't open, the message also offers "Pick from gallery".
- **Accessibility:** 48 dp targets; tooltips "Snap page" / "Pick from gallery"; screen readers hear "Snap page: <title>" and
  "Pick from gallery: <title>" (five identical buttons wouldn't say which book). Checked with Flutter's tap-target and
  labelled-tap-target guidelines, and a very long title at 1.3× text (no overflow).
- **Tests:** `test/snap_flow_test.dart` (fake camera/screens: right book, stale row, cancel, back out, camera failure →
  gallery, deleted book, double tap). `integration_test/home_snap_test.dart` runs the real Home, SQLite and ML Kit on the
  emulator with a repo page photo standing in for the camera (header comment says how to push it).
- Gotcha: `flutter test integration_test/...` overwrites `build/app/outputs/flutter-apk/app-debug.apk` with the *test* app,
  which sits on the splash screen waiting for a test driver. Rebuild (`flutter build apk --debug`) before installing by hand.

## Home-screen widget (Step 7)
```
any save/edit/delete ─> LibraryChanged.notify() ─┬─> Home reloads (ValueNotifier listener)
                                                 └─> HomeWidgetService.refresh()
      picks books.first (reading first, most recent activity) + latest session
      → LeftOff snippet, "p. X / Y", progress %, note, local cover path
      → home_widget saves strings to SharedPreferences → updateWidget()
                                                       ↓ (broadcast)
      PageSnapWidgetProvider.kt (native) reads the strings → fills RemoteViews → launcher draws it
tap ─> PendingIntent pagesnap://book?id=N ─> MainActivity ─> HomeWidget.launches stream ─> push BookDetailScreen
```
- **Why native views:** a widget is drawn by the launcher process, not our app, from a description of plain Android views
  (`RemoteViews`: TextView, ImageView, ProgressBar, LinearLayout…). Flutter can't run there, so all logic stays in Dart and the
  Kotlin class just fills in fields. Keys shared between the two: `book_id, title, pages, progress, left_off, note, cover_path`.
- **Covers:** RemoteViews can't download a URL, so `CoverCache` saves `<app docs>/covers/<id>.jpg`. Kotlin decodes it
  downsampled to ≤ 300 px tall, because widget bitmaps travel to the launcher over IPC with a size cap and an oversize one makes
  the update silently fail. Open Library returns a 1×1 GIF for "no cover", so files < 1 KB are ignored → title placeholder.
  - **Correction (cover-cache fix):** these notes used to say covers were saved "when a book is added". Not true: until this fix
    only the widget's current book was ever saved, and the app itself never read the file. Flutter's `Image.network` cache is
    in memory only, so every cold start re-downloaded every cover and Home (the first screen) showed title placeholders for
    a few seconds, and always when offline.
  - **Now:** every widget refresh (app start + every change) runs `CoverCache.ensureAll` in the background, which saves each
    book's cover once. `BookCover(bookId: …)` on Home and Book detail shows the saved file first (instant, offline) and falls
    back to the network. Title search / Confirm book have no saved book yet, so they still use the network.
  - **Details:** one shared download per book (in-flight map, no duplicates); written to `.tmp` then renamed (an app killed
    mid-write can't leave a half cover); image signature checked (an HTML error page isn't saved as a cover); a file that won't
    decode is deleted and downloaded again; offline / 5xx are retried next refresh; a definite "no cover" (404 / tiny GIF) is
    remembered with a `<id>.none` marker so it isn't asked again every launch; deleting a book removes all of it, and a
    download finishing after the delete isn't written back.
- **Dark mode:** colours in `res/values/widget_colors.xml` + `res/values-night/`; the launcher picks the right set automatically.
- **No timer** (`updatePeriodMillis=0`): the app pushes updates on every data change, so nothing wakes the phone periodically.
- **One place to notify** (`LibraryChanged`): every mutation calls it, so the widget and Home can't go stale, including when a
  book was opened from the widget and Home isn't the screen that pushed it.
- Widget refresh never throws (try/catch) and runs un-awaited, so a widget problem can't block or break saving progress.
- Book detail handles a widget tap for a book deleted since (shows a message instead of spinning forever).
- Widget-picker preview uses a copy of the layout with sample text (`pagesnap_widget_preview.xml`).
- Testing gotcha: `adb shell am force-stop` cancels the app's PendingIntents, so widget taps do nothing until the widget is
  redrawn (open the app once). Real users never force-stop like that; use `am kill` to test a cold start.

## "Where you left off" (replaces the AI recap)
- **Decision:** AI recaps dropped for now to keep the project free (no paid LLM API). Instead, on-device and offline:
  the last 1–2 sentences of the latest snap's OCR text + the user's note. `lib/services/left_off.dart`, shown by `LeftOffCard` and the widget.
- **How the cleaning works** (pure Dart, unit-tested on the real Dorian p117 photo text in `test/fixtures/`):
  1. Drop lines with < 3 letters (page numbers like `117` / `II7`), mostly-symbol lines, and mostly-UPPERCASE lines (running headers).
  2. Body lines on a page have similar length. Take the 75th-percentile length as "typical" and drop lines shorter than 60% of it:
     that removes cut-off fragments from the facing page of a two-page spread (the real photo interleaves them line by line).
     Exception: a short line that finishes an unfinished kept line ("had access.") is a paragraph end, so it stays.
  3. Re-join `hid-` + `den` → `hidden`; split into sentences (not after Mr./Dr./St.); keep the last 1–2 (≤ 260 chars).
     If the page stops mid-sentence, show the last full sentence + the unfinished one with "…", since that's exactly where they stopped.
- **Two-page spreads** (`lib/services/page_columns.dart`): OCR sorts lines by height, so on a photo of an open book it reads
  straight across both pages and the text mixes (real p.66: "…hidden as he was covered in the she might come into his room
  appreciated her playing…"). At snap time, while word positions are still known, the photo is split into columns and only the
  column containing the saved page number is stored (`OcrResult.pageTextFor(page)`); if neither or both columns have it, the
  bigger one wins when it's ≥3× the other (a cut-off strip of the facing page), else nothing is stored ("unreliable").
  - Gutter search: try slanted lines x = a + b·(y − mid), slope ±0.2, 300 positions; keep the widest corridor no word box
    crosses, with ≥5 words on ≥3 rows on each side. Lines ML Kit merged across both pages are cut using word boxes.
  - Minimum gutter width 0.6 line heights. Measured on the real photos: the widest *straight* corridor is only ~1 line height
    (p.66 1.01, p.117 1.13) because pages curve towards the spine; gaps between words on one page are ~0.5. My first guess
    (1.5) rejected both real spreads, which is why the probe on real photos mattered.
  - Started from a discarded attempt by another session (reviewed, reused with that width guard + tests).
- **Reliability gate**: a snippet is hidden when it has < 6 words or > 20% broken-looking words (digits mixed in, no vowels,
  "rOom"-style case). Then Book detail/widget show the note, or "You stopped on p. X." Better nothing than garbled text.
- **Real-photo probe**: `integration_test/real_photos_test.dart` runs ML Kit on photos copied into the app's private folder on
  the emulator, prints before/after and dumps OCR boxes, which are saved as `test/fixtures/ocr_spread_p66.jsonl` /
  `p117.jsonl` and used by host unit tests. Gotcha: `flutter test integration_test` **uninstalls the app afterwards**, wiping its
  data (and home-screen widget).
- Limits: words hidden by a hand or curled into the spine are simply missing (p.66 still reads "so though about the others" for
  "thoughtless"); geometry can't recover them. Sessions saved before this fix keep their mixed text until the next snap.
- Computed when displayed rather than stored: no DB migration, and it works for sessions saved before the feature existed.
- The `recaps` table stays in the schema (harmless, empty) so the AI recap can come back without a migration.
- **Upgrade path (free AI recap):** point the existing `worker/` at a free-tier model, e.g. Google's Gemini API free tier
  (key from Google AI Studio, stored as a Worker secret exactly like the Anthropic key would have been). Only `src/index.ts`'s model call
  changes; validation, prompt, rate limiting and the app contract stay. Caveats: free tiers are rate-limited, and on Google's free tier
  prompts may be used to improve their products. That matters because it's the user's reading text, so tell users (check current terms).

## Recap Worker (Step 5, built then shelved) — `worker/`
**Status:** built and deployed once (with a KV namespace) but **no API key was ever set** and the app never calls it. The deployed
Worker and its KV namespace were **deleted from Cloudflare** (2026-12-19); only the code stays in the repo for the upgrade path above.
To revive: `wrangler kv namespace create RATE_LIMIT` → put the id in `wrangler.jsonc` → `wrangler secret put <KEY>` → `wrangler deploy`.

A Cloudflare Worker (TypeScript, ≈ a tiny serverless Flask endpoint) holds the Anthropic key so the APK never does.
```
App ──POST /recap {deviceId, title, author, sessions[≤5]: {page, pageText, note}}──> Worker
Worker: size check (≤32 KB) → validate → KV rate limit → Claude (claude-haiku-5-5) → {recap, question, answer, remainingToday}
```
- Files: `src/validate.ts` (pure input checks), `src/prompt.ts` (system prompt + message builder), `src/index.ts` (HTTP, KV, model call).
  Unit tests: `npm test` (Node's built-in test runner ≈ pytest-lite).
- **Model**: `claude-haiku-5-5`, the current small/cheap Claude ($0.10 / $0.50 per million input/output tokens), `effort: "low"`.
  A recap is ~1–2k input tokens → a fraction of a cent.
- **Reliable JSON**: the official SDK's `messages.parse()` with a zod schema (`output_config.format`) = *structured outputs*: the API
  constrains the reply to the schema, so no "please answer in JSON" regex parsing. `stop_reason === "refusal"` checked before reading.
- **Prompt rules** (SPEC): only provided text/notes, no outside knowledge of the book, no spoilers, recap ≤ 25 words, question answerable
  from the text. The 25-word cap is also enforced in code (`capWords`) in case the model runs long.
- **Prompt injection**: OCR text goes inside `<page>` tags and `<`/`>` in it are replaced, so a page can't "close" the tag and pose as
  instructions; the system prompt says page text is content, never instructions.
- **Rate limit**: KV keys `d:<deviceId>:<UTC date>` (3/day) and `g:<date>` (300/day for everyone, a cost backstop because deviceIds are
  client-generated and could be faked). Only *successful* recaps count. KV is eventually consistent, so two simultaneous requests could
  both pass; acceptable at this scale. Keys expire after 2 days.
- **Errors** are JSON `{error, message}` with a friendly `message` the app can show as-is: 400 bad_request, 413 too_large,
  422 not_enough_text, 429 daily_limit / busy, 502 upstream / no_recap, 503 busy.
- **Secrets**: `ANTHROPIC_API_KEY` is set with `wrangler secret put` (typed into the terminal prompt, stored encrypted by Cloudflare).
  Never in `wrangler.jsonc`, `.dev.vars` or git.

## Release APK for friends (Step 8)

**Signing.** Android only installs an *update* if it's signed with the same key as the installed app, so the release key is
the app's identity — lose it and friends must uninstall (losing their data) to get a new version.
- Keystore: `~/Keystores/pagesnap/pagesnap-release.jks` (PKCS12, RSA 4096, alias `pagesnap`, valid ~27 years), with its
  passwords in `~/Keystores/pagesnap/key.properties`. Both are outside the repo; the folder is `chmod 700`.
- `android/key.properties` (a copy that points at the keystore) is what Gradle reads. It's gitignored, as are `*.jks`/`*.keystore`.
- `android/app/build.gradle.kts` signs release builds with it; with no key.properties (fresh clone) it falls back to debug keys
  so the build still works — but those APKs can't update friends' installs.
- Python analogy: key.properties is a `.env` file the build loads; the .jks is the private key it unlocks.

**Build.** `flutter build apk --release --split-per-abi` → `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (~37 MB).
The universal `flutter build apk --release` is ~96 MB because it bundles native code (ML Kit, Flutter engine) for 3 CPU types;
arm64 covers practically every Android phone from the last ~8 years.
- Version codes: split APKs get `1000×ABI + build` (arm64 = 2001), the universal one just `1`. Android refuses downgrades, so
  **always ship the arm64 split** — a friend on 2001 can't then install a universal build 2. Bump `version:` in pubspec.yaml
  (`1.0.1+2`) for every update.

**Debug-only features stripped.** They sit behind `if (kDebugMode)`, a compile-time constant, so the release compiler removes the
code entirely. Verified: `strings lib/arm64-v8a/libapp.so` finds "Debug: add sample books" 0×, "Debug: OCR details" 0×,
control string "Save progress" 1×.

**Release smoke test (emulator, arm64 APK).** R8 shrinks/renames Java/Kotlin code in release, which can break plugins that work in
debug, so the exact friend APK was installed and run: title search (network), add book + cover, gallery pick → ML Kit OCR →
page 66 auto-detected → same "Where you left off" text as debug, widget added from the widget picker, and tapping it after
`am kill` opened the book. No crashes in logcat.

## Key decisions & trade-offs

| Decision | Why | Trade-off |
|---|---|---|
| `mobile_scanner` for barcodes (spec allowed it) | Gives a live camera viewfinder that auto-detects; uses Google ML Kit underneath | Bigger dependency than raw ML Kit, but saves writing our own camera preview |
| `google_mlkit_text_recognition` for OCR | On-device, offline, free, returns text blocks *with bounding boxes* (needed to find numbers near top/bottom of page) | Adds ~MBs to APK; Latin script model is enough |
| `image_picker` for the page photo | Uses the system camera app: zero camera UI code | Less control (no live overlay), fine for v1 |
| `sqflite` (raw SQL) over `drift` | No code generation step, SQL is readable, 3 small tables | Manual `toMap/fromMap`; no compile-time query checking |
| Device UUID stored in SQLite (`app_meta` table) | Avoids an extra package (`shared_preferences`) | — |
| "Pick from gallery" next to every camera action (barcode + page snap) | Development happens on an emulator (developer has an iPhone); dragging a test photo onto the emulator puts it in the gallery. Barcode-from-file uses `MobileScannerController.analyzeImage(path)`, page photos go through the same OCR path either way | One extra button per screen; also genuinely useful for real users (photo taken earlier) |
| Cover shown via `Image.network` with text placeholder fallback | Zero extra code/storage; offline or missing covers still look fine | Fetches cover images from Google/Open Library (part of book lookup). **Later:** replaced by saved local files first, network second (see Home-screen widget → Covers) |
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
- **Cover-cache bugs caught by unit tests before reaching the app:** (a) `whenComplete(() => map.remove(id))` returns the removed
  Future, and `whenComplete` waits for a returned Future, so every download waited on itself forever (fix: block body);
  (b) `map[id] != epoch` compared `null` with `0` for a never-deleted book, so every download was thrown away (fix: `?? 0`).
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
