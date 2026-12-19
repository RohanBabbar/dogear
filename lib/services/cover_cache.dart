import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/book.dart';

/// Keeps a local copy of each book's cover at `<app docs>/covers/<id>.jpg`.
///
/// WHY: the home-screen widget is drawn by the launcher from native Android
/// views (RemoteViews), which can't load an image from a URL. It can only show
/// a bitmap we hand it, so the cover must already be on disk.
class CoverCache {
  static Future<File> _fileFor(int bookId) async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'covers', '$bookId.jpg'));
  }

  /// Path of the local cover, downloading it first if needed.
  /// Null when the book has no cover URL or the download fails (offline);
  /// the next call simply tries again.
  static Future<String?> ensure(Book book, {http.Client? client}) async {
    final id = book.id;
    final url = book.coverUrl;
    if (id == null || url == null) return null;
    final file = await _fileFor(id);
    if (await file.exists() && await file.length() > 0) return file.path;
    final c = client ?? http.Client();
    try {
      final res = await c
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      // Open Library answers a missing cover with a tiny 1×1 GIF; skip those.
      if (res.statusCode != 200 || res.bodyBytes.length < 1000) return null;
      await file.parent.create(recursive: true);
      await file.writeAsBytes(res.bodyBytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    } finally {
      if (client == null) c.close();
    }
  }

  static Future<void> delete(int bookId) async {
    final file = await _fileFor(bookId);
    if (await file.exists()) await file.delete();
  }
}
