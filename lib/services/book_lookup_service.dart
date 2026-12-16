import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Book details found online. Any field can be missing, especially
/// [totalPages], so the confirm screen makes everything editable.
class BookInfo {
  final String? title;
  final String? author;
  final String? coverUrl;
  final int? totalPages;

  const BookInfo({this.title, this.author, this.coverUrl, this.totalPages});

  bool get isEmpty => title == null;

  /// Keep our values, fill gaps from [other].
  BookInfo fillFrom(BookInfo other) => BookInfo(
    title: title ?? other.title,
    author: author ?? other.author,
    coverUrl: coverUrl ?? other.coverUrl,
    totalPages: totalPages ?? other.totalPages,
  );
}

enum LookupStatus { found, notFound, offline }

class LookupResult {
  final LookupStatus status;
  final BookInfo? info; // non-null only when status == found
  const LookupResult(this.status, [this.info]);
}

/// One Open Library title-search match.
class SearchHit {
  final BookInfo info;
  final int? year; // first publication year, shown to tell editions apart
  const SearchHit(this.info, this.year);
}

class SearchResult {
  final LookupStatus status;
  final List<SearchHit> hits; // empty unless status == found
  const SearchResult(this.status, [this.hits = const []]);
}

/// Looks up an ISBN on Google Books, falling back to Open Library.
/// The ONLY network calls the app makes on Day 1.
class BookLookupService {
  // Injected so unit tests can pass a fake client (http's MockClient).
  final http.Client _client;
  BookLookupService({http.Client? client}) : _client = client ?? http.Client();

  static const _timeout = Duration(seconds: 8);

  Future<LookupResult> lookup(String isbn13) async {
    var offlineErrors = 0;

    BookInfo? google;
    try {
      google = await _google(isbn13);
    } on _NetworkError {
      offlineErrors++;
    }

    // Open Library is tried when Google has nothing OR is missing fields;
    // page count in particular is often absent from Google Books.
    BookInfo? openLib;
    final needMore =
        google == null ||
        google.totalPages == null ||
        google.coverUrl == null ||
        google.author == null;
    if (needMore) {
      try {
        openLib = await _openLibrary(isbn13);
      } on _NetworkError {
        offlineErrors++;
      }
    }

    final merged = google != null
        ? (openLib != null ? google.fillFrom(openLib) : google)
        : openLib;
    if (merged != null && !merged.isEmpty) {
      return LookupResult(LookupStatus.found, merged);
    }
    // Both requests failed at the network level → treat as offline so the
    // UI can say "no internet" rather than "book not found".
    if (offlineErrors == 2) return const LookupResult(LookupStatus.offline);
    return const LookupResult(LookupStatus.notFound);
  }

  /// Title search on Open Library (no key needed). Used when a book has no
  /// barcode, or its ISBN isn't in any database (common for local reprints).
  Future<SearchResult> searchByTitle(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const SearchResult(LookupStatus.notFound);
    final uri = Uri.https('openlibrary.org', '/search.json', {
      // General `q` search ranks far better than `title=` (tested: for
      // "metamorphosis", title= put Kafka 3rd) and also matches authors,
      // so "metamorphosis kafka" works. Classics may come back under their
      // original title (e.g. "Die Verwandlung"); the title stays editable.
      'q': q,
      // Only the fields we show: keeps the response small (the default
      // includes every ISBN of every edition).
      'fields':
          'title,subtitle,author_name,first_publish_year,cover_i,'
          'number_of_pages_median',
      'limit': '20',
    });
    final Map<String, dynamic>? json;
    try {
      json = await _getJson(uri);
    } on _NetworkError {
      return const SearchResult(LookupStatus.offline);
    }
    final docs = (json?['docs'] as List?) ?? [];
    final hits = <SearchHit>[];
    for (final d in docs.cast<Map>()) {
      final title = _joinTitle(d['title'] as String?, d['subtitle'] as String?);
      if (title == null) continue;
      final authors = (d['author_name'] as List?)?.cast<String>();
      final coverId = d['cover_i'] as int?;
      final pages = d['number_of_pages_median'] as int?;
      hits.add(
        SearchHit(
          BookInfo(
            title: title,
            author: (authors == null || authors.isEmpty)
                ? null
                // Some entries list translators/editors too; first 2 is enough.
                : authors.take(2).join(', '),
            coverUrl: coverId == null
                ? null
                : 'https://covers.openlibrary.org/b/id/$coverId-M.jpg',
            // Median across editions: a good guess, but the confirm screen
            // still asks the user to check their own copy.
            totalPages: (pages != null && pages > 0) ? pages : null,
          ),
          d['first_publish_year'] as int?,
        ),
      );
    }
    return hits.isEmpty
        ? const SearchResult(LookupStatus.notFound)
        : SearchResult(LookupStatus.found, hits);
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    try {
      final res = await _client.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return null; // e.g. 404, 429 quota
      return jsonDecode(res.body) as Map<String, dynamic>;
    } on SocketException {
      throw _NetworkError();
    } on TimeoutException {
      throw _NetworkError();
    } on http.ClientException {
      throw _NetworkError();
    } on FormatException {
      return null; // unexpected non-JSON body
    }
  }

  Future<BookInfo?> _google(String isbn) async {
    final json = await _getJson(
      Uri.parse('https://www.googleapis.com/books/v1/volumes?q=isbn:$isbn'),
    );
    final items = json?['items'] as List?;
    if (items == null || items.isEmpty) return null;
    final v = (items.first as Map)['volumeInfo'] as Map? ?? {};

    final title = _joinTitle(v['title'] as String?, v['subtitle'] as String?);
    final authors = (v['authors'] as List?)?.cast<String>();
    final pages = v['pageCount'] as int?;
    final images = v['imageLinks'] as Map?;
    var cover = (images?['thumbnail'] ?? images?['smallThumbnail']) as String?;
    if (cover != null) {
      // Google returns http:// URLs; Android blocks cleartext HTTP by default.
      // edge=curl adds a fake page-curl effect to the image; remove it.
      cover = cover
          .replaceFirst('http://', 'https://')
          .replaceAll('&edge=curl', '');
    }
    return BookInfo(
      title: title,
      author: (authors == null || authors.isEmpty) ? null : authors.join(', '),
      coverUrl: cover,
      // Google sometimes reports 0 for unknown page counts.
      totalPages: (pages != null && pages > 0) ? pages : null,
    );
  }

  Future<BookInfo?> _openLibrary(String isbn) async {
    final key = 'ISBN:$isbn';
    final json = await _getJson(
      Uri.parse(
        'https://openlibrary.org/api/books?bibkeys=$key&format=json&jscmd=data',
      ),
    );
    final d = json?[key] as Map?;
    if (d == null) return null;

    final authors = (d['authors'] as List?)
        ?.map((a) => (a as Map)['name'] as String?)
        .whereType<String>()
        .toList();
    final cover = d['cover'] as Map?;
    final pages = d['number_of_pages'] as int?;
    return BookInfo(
      title: _joinTitle(d['title'] as String?, d['subtitle'] as String?),
      author: (authors == null || authors.isEmpty) ? null : authors.join(', '),
      coverUrl: (cover?['medium'] ?? cover?['small']) as String?,
      totalPages: (pages != null && pages > 0) ? pages : null,
    );
  }

  static String? _joinTitle(String? title, String? subtitle) {
    if (title == null || title.trim().isEmpty) return null;
    if (subtitle == null || subtitle.trim().isEmpty) return title.trim();
    return '${title.trim()}: ${subtitle.trim()}';
  }
}

class _NetworkError implements Exception {}
