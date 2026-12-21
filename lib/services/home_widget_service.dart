import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/book_repository.dart';
import '../data/session_repository.dart';
import '../models/book.dart';
import 'cover_cache.dart';
import 'left_off.dart';

/// Pushes the "current book" to the Android home-screen widget.
///
/// Data goes into SharedPreferences (via home_widget) as plain strings, then
/// the native `PageSnapWidgetProvider` (Kotlin) redraws from them.
/// Keys here must match PageSnapWidgetProvider.kt.
class HomeWidgetService {
  static const _provider = 'com.rohanbabbar.pagesnap.PageSnapWidgetProvider';

  /// Tapping the widget opens `pagesnap://book?id=<id>`.
  static int? bookIdFromUri(Uri uri) =>
      uri.host == 'book' ? int.tryParse(uri.queryParameters['id'] ?? '') : null;

  /// Never throws: a widget problem must not break saving progress.
  static Future<void> refresh() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final books = await BookRepository().getAll();
      // getAll() = reading books first, most recent activity first, so the
      // first one is "the book you're reading now".
      final Book? book = books.isEmpty ? null : books.first;
      if (book == null) {
        await _save({'book_id': '', 'title': '', 'cover_path': ''});
      } else {
        final sessions = await SessionRepository().forBook(book.id!);
        final latest = sessions.isEmpty ? null : sessions.first;
        final snippet = latest == null
            ? null
            : LeftOff.fromPageText(latest.pageText);
        final finished = book.status == BookStatus.finished;
        await _save({
          'book_id': '${book.id}',
          'title': book.title,
          'pages': finished
              ? 'Finished · ${book.totalPages} pages'
              : 'p. ${book.currentPage} / ${book.totalPages}',
          'progress': '${(book.progress * 100).round()}',
          'left_off': latest == null
              ? 'Snap a page to see where you left off.'
              : snippet != null
              ? '“$snippet”'
              // Unreadable text → the note line alone, or just the page.
              : (latest.note ?? '').isEmpty
              ? 'You stopped on p. ${latest.page}.'
              : '',
          'note': latest?.note ?? '',
          'cover_path': await CoverCache.ensure(book) ?? '',
        });
      }
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
      // Then save every other book's cover too, so Home shows them offline
      // and without re-downloading. Background: nothing waits for it.
      unawaited(CoverCache.ensureAll(books));
    } catch (e) {
      debugPrint('Widget refresh failed: $e');
    }
  }

  static Future<void> _save(Map<String, String> data) async {
    for (final entry in data.entries) {
      await HomeWidget.saveWidgetData<String>(entry.key, entry.value);
    }
  }
}
