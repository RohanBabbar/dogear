# PageSnap — spec

A small Flutter app for people who read physical books. Snap a photo of the page you stopped on: the app reads the page number, updates your progress, and a home-screen widget shows a one-line recap of where you left off.

Free side project, shared with friends. No accounts, no ads, no analytics.

## Goals (v1)
- Add a book by scanning its barcode.
- Log progress by photographing the current page (no typing in the normal case).
- Optional short note per session ("the twist was…").
- AI recap + one recall question, built ONLY from the user's own captured page text and notes.
- Android home-screen widget: cover, title, progress bar, latest recap.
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
- Recap backend: one Cloudflare Worker (free tier) that holds the Anthropic API key. The app never contains the key.

## Data model
- Book: id, isbn, title, author, coverUrl, totalPages, currentPage, status (reading/finished), addedAt
- Session: id, bookId, page, pageText (OCR, trimmed), note (nullable), createdAt
- Recap: bookId, recapText, question, answer, createdAt (latest one per book is enough)
- Device id: random UUID generated on first launch, stored locally (used only for rate limiting).

## Screens
1. Home: list of books (cover, title, progress %). FAB: "Add book".
2. Add book: barcode scanner → fetched details → confirm. Manual entry fallback.
3. Book detail: big "Snap page" button, progress, latest recap/question (tap to reveal answer), session history.
4. Snap flow: camera → OCR → detected page number shown in an editable field (pre-filled) → optional note → Save.

## Page number detection
- From OCR blocks, take standalone integers (1–4 digits) located near the top or bottom of the image.
- Prefer the candidate closest to (lastPage, lastPage + 80] and ≤ totalPages.
- If none is plausible, leave the field empty and focus it. User can always edit.

## Recap
- Trigger after saving a session (and when the user taps "Refresh recap").
- App sends to Worker: deviceId, book title + author, last ~5 sessions (page, pageText, note).
- Worker calls the Anthropic Messages API (model: a small, cheap one, e.g. `claude-haiku-5-5`) and returns JSON `{recap, question, answer}`.
- Prompt rules: use ONLY the provided text and notes; do not use outside knowledge of the book; no spoilers; recap ≤ 25 words; question answerable from the provided text.
- Worker rate-limits: max 3 recaps per deviceId per day (Cloudflare KV). Returns a friendly error when exceeded.
- App handles offline/errors gracefully: progress still saves, recap just doesn't update.

## Widget
- Shows the most recently read book: cover (or title placeholder), progress bar + "p. 142 / 380", latest recap (or "Snap a page to get a recap").
- Tapping opens that book's detail screen.
- Updates whenever a session or recap is saved.

## Sharing with friends
- Build a release APK; later, Play Console internal testing.
- Worker URL in a config file; API key only as a Worker secret.

## Done means
- On a real Android phone: add a real book by barcode, snap 3 pages over a "session", see progress and a sensible recap on the widget.
- Works in dim light on a curved page at least most of the time; manual page edit always works.
- A friend can install the APK and use it without any setup.
