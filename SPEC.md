# PageSnap — spec

A small Flutter app for people who read physical books. Snap a photo of the page you stopped on: the app reads the page number, updates your progress, and a home-screen widget shows where you left off (the last lines you read, plus your note).

Free side project, shared with friends. No accounts, no ads, no analytics.

## Goals (v1)
- Add a book by scanning its barcode.
- Log progress by photographing the current page (no typing in the normal case).
- Optional short note per session ("the twist was…").
- "Where you left off": the last 1–2 sentences of the most recent snapped page (cleaned OCR text) plus the user's note. Computed on the device, no network.
- ~~AI recap + recall question~~: deferred (cost). See "Recap (deferred)" below.
- Android home-screen widget: cover, title, progress bar, "where you left off".
- Shareable with friends as an APK / Play internal testing.

## Non-goals (v1)
- iPhone build/widget (keep code cross-platform, but don't block on iOS).
- Accounts, cloud sync, social features, ebooks/Kindle.
- Storing photos. Process the image, keep the extracted text, delete the image.

## Tech
- Flutter (latest stable), Android target first.
- Barcode: `google_mlkit_barcode_scanning` (or `mobile_scanner`).
- OCR: `google_mlkit_text_recognition` (on-device, offline).
- Camera: `image_picker` (camera source) is fine for v1.
- Storage: `sqflite` or `drift`, all data local.
- Widget: `home_widget` + a native Android widget layout.
- Book metadata: Google Books API (`/volumes?q=isbn:<isbn>`), fallback Open Library; manual entry if both fail.
- Recap backend (deferred, not used by the app): `worker/` holds a Cloudflare Worker that would hold an LLM API key. The app never contains a key and makes no recap calls.

## Data model
- Book: id, isbn, title, author, coverUrl, totalPages, currentPage, status (reading/finished), addedAt
- Session: id, bookId, page, pageText (OCR, trimmed), note (nullable), createdAt
- Recap: bookId, recapText, question, answer, createdAt (table exists for the deferred AI recap; unused)
- Device id: random UUID generated on first launch, stored locally (used only for rate limiting).

## Screens
1. Home: list of books (cover, title, progress %), each with camera and gallery buttons that go straight to "Snap page" for that book. FAB: "Add book".
2. Add book: barcode scanner → fetched details → confirm. Manual entry fallback.
3. Book detail: big "Snap page" button, progress, "Where you left off" card, session history; menu: mark finished, edit page count, delete.
4. Snap flow: camera → OCR → detected page number shown in an editable field (pre-filled) → optional note → Save.

## Page number detection
- From OCR blocks, take standalone integers (1–4 digits) located near the top or bottom of the image.
- Prefer the candidate closest to (lastPage, lastPage + 80] and ≤ totalPages.
- If none is plausible, leave the field empty and focus it. User can always edit.

## Where you left off (on-device)
- Source: the most recent session's stored OCR text + its note. Computed when shown (Book detail, widget); nothing extra stored.
- Two-page photos: at snap time the OCR words are split into columns at the gutter and only the column with the saved page number
  is stored as the session's text (if that can't be decided, no text is stored).
- Cleaning: drop page numbers, ALL-CAPS running headers, symbol junk, and lines much shorter than a typical body line (cut-off
  fragments from the facing page of a spread); re-join hyphenated line breaks.
- Output: the last 1–2 sentences (≤ 260 chars). If the page stops mid-sentence, the last full sentence + the unfinished one with "…".
  If nothing readable remains or it looks garbled (< 6 words, > 20% broken words): show the note only, or "You stopped on p. X."

## Recap (deferred)
Originally: after each session, a Cloudflare Worker would call an LLM for a ≤25-word recap + recall question, built only from the user's
captured text, rate-limited to 3/device/day. Built in `worker/` but not deployed with a key and not called by the app, to keep the
project free to run. Possible later: a free-tier model (e.g. Gemini) behind the same Worker.

## Widget
- Shows the most recently read book: cover (or title placeholder), progress bar + "p. 142 / 380", where you left off (or "Snap a page to see where you left off.").
- Tapping opens that book's detail screen.
- Updates whenever a session is saved or a book changes.

## Sharing with friends
- Build a release APK; later, Play Console internal testing.
- No keys or backend needed: the only network calls are the book lookup (Google Books / Open Library) and cover downloads.

## Done means
- On a real Android phone: add a real book by barcode, snap 3 pages over a "session", see progress and a sensible "where you left off" on the widget.
- Works in dim light on a curved page at least most of the time; manual page edit always works.
- A friend can install the APK and use it without any setup.
