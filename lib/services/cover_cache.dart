import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/book.dart';

/// Keeps a local copy of each book's cover at `<app docs>/covers/<id>.jpg`.
///
/// WHY: the home-screen widget is drawn by the launcher from native Android
/// views (RemoteViews), which can't load an image from a URL, so the cover
/// must be on disk. The app reads the same file ([cachedFile]) so covers show
/// instantly and offline instead of re-downloading on every launch (Flutter's
/// own image cache lives in memory only).
class CoverCache {
  /// Open Library answers "no cover" with a tiny 1×1 GIF; anything this small
  /// isn't a real cover.
  static const minBytes = 1000;

  static Directory? _dir;

  /// Downloads in progress, per book: a second caller gets the same Future
  /// instead of starting a duplicate download.
  static final _inFlight = <int, Future<String?>>{};

  /// Bumped by [delete]; a download that started before the delete must not
  /// write the file back afterwards.
  static final _epoch = <int, int>{};

  /// A sweep over all books ([ensureAll]) is running / another was requested
  /// meanwhile.
  static Future<void>? _sweep;
  static List<Book>? _pendingSweep;

  /// Call once before runApp (resolves the documents folder, so
  /// [cachedFile] can answer synchronously while building widgets).
  /// [dir] is for tests.
  static Future<void> init({Directory? dir}) async {
    _dir = dir ?? await getApplicationDocumentsDirectory();
  }

  @visibleForTesting
  static void resetForTest() {
    _dir = null;
    _inFlight.clear();
    _epoch.clear();
    _sweep = null;
    _pendingSweep = null;
  }

  static int _epochOf(int id) => _epoch[id] ?? 0;

  static Future<Directory> _root() async =>
      _dir ??= await getApplicationDocumentsDirectory();

  static File _coverIn(Directory root, int id) =>
      File(p.join(root.path, 'covers', '$id.jpg'));

  /// "The server has no cover for this book": stops us asking again on every
  /// launch. Only written for a definite answer (404 / tiny placeholder),
  /// never for network errors, which are retried.
  static File _noCoverIn(Directory root, int id) =>
      File(p.join(root.path, 'covers', '$id.none'));

  /// The saved cover, if there is a plausible one; never touches the network.
  /// Synchronous (one file stat) so BookCover can pick it in build().
  /// Null before [init], for unsaved books, and when nothing is cached.
  static File? cachedFile(int? bookId) {
    final root = _dir;
    if (root == null || bookId == null) return null;
    final file = _coverIn(root, bookId);
    try {
      return file.existsSync() && file.lengthSync() >= minBytes ? file : null;
    } on FileSystemException {
      return null;
    }
  }

  /// Path of the local cover, downloading it first if needed. Null when the
  /// book has no cover (or the server has none), or the download failed
  /// (offline); a failed download is simply tried again on the next call.
  static Future<String?> ensure(Book book, {http.Client? client}) {
    final id = book.id;
    final url = book.coverUrl;
    if (id == null || url == null || url.isEmpty) return Future.value(null);
    return _inFlight[id] ??= _ensure(id, url, client).whenComplete(() {
      // Block body on purpose: `=> _inFlight.remove(id)` would return this
      // same Future, and whenComplete would wait for it forever.
      _inFlight.remove(id);
    });
  }

  static Future<String?> _ensure(
    int id,
    String url,
    http.Client? client,
  ) async {
    final epoch = _epochOf(id);
    final root = await _root();
    final file = _coverIn(root, id);
    if (await _isValid(file)) return file.path;
    if (await _noCoverIn(root, id).exists()) return null;
    // Exists but invalid (truncated/corrupt): drop it and download again.
    if (await file.exists()) await file.delete();

    final c = client ?? http.Client();
    try {
      final res = await c
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      final bytes = res.bodyBytes;
      if (_epochOf(id) != epoch) return null; // book deleted meanwhile
      final definitelyNone =
          res.statusCode == 404 ||
          (res.statusCode == 200 &&
              (bytes.length < minBytes || !_looksLikeImage(bytes)));
      if (definitelyNone) {
        await file.parent.create(recursive: true);
        await _noCoverIn(root, id).writeAsString('');
        return null;
      }
      if (res.statusCode != 200) return null; // 5xx etc.: retry later
      await file.parent.create(recursive: true);
      // Write to a temp file and rename: an app killed mid-write must not
      // leave a half file that looks like a cover.
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      if (_epochOf(id) != epoch) {
        await tmp.delete();
        return null;
      }
      await tmp.rename(file.path);
      return file.path;
    } catch (_) {
      return null; // offline / timeout: next refresh retries
    } finally {
      if (client == null) c.close();
    }
  }

  /// Caches every book's cover, one at a time, in the background. Books
  /// already cached return after a quick file check, so calling this on
  /// every library change costs almost nothing. If a sweep is already
  /// running, the newest book list is swept again once it finishes.
  static Future<void> ensureAll(List<Book> books, {http.Client? client}) {
    if (_sweep != null) {
      _pendingSweep = books;
      return _sweep!;
    }
    Future<void> run(List<Book> list) async {
      for (final book in list) {
        await ensure(book, client: client);
      }
      final next = _pendingSweep;
      _pendingSweep = null;
      if (next != null) await run(next);
    }

    return _sweep = run(books).whenComplete(() {
      _sweep = null;
    });
  }

  /// The saved file couldn't be decoded: remove it so the next refresh
  /// downloads a fresh copy (until then BookCover uses the network).
  static Future<void> discard(int bookId) async {
    final file = _coverIn(await _root(), bookId);
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Already gone or locked; the next ensure() tries again.
    }
  }

  /// Removes everything saved for a deleted book.
  static Future<void> delete(int bookId) async {
    _epoch[bookId] = _epochOf(bookId) + 1;
    _inFlight.remove(bookId);
    final root = await _root();
    final cover = _coverIn(root, bookId);
    for (final f in [
      cover,
      _noCoverIn(root, bookId),
      File('${cover.path}.tmp'),
    ]) {
      if (await f.exists()) await f.delete();
    }
  }

  static Future<bool> _isValid(File file) async {
    try {
      if (!await file.exists() || await file.length() < minBytes) return false;
      final raf = await file.open();
      try {
        return _looksLikeImage(await raf.read(12));
      } finally {
        await raf.close();
      }
    } on FileSystemException {
      return false;
    }
  }

  /// JPEG, PNG, GIF or WebP signature. Rejects e.g. an HTML error page
  /// served with status 200.
  static bool _looksLikeImage(List<int> b) {
    if (b.length < 12) return false;
    final jpeg = b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
    final png = b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;
    final gif = b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46;
    final webp =
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50;
    return jpeg || png || gif || webp;
  }
}
