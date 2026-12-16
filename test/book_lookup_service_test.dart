import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pagesnap/services/book_lookup_service.dart';

const isbn = '9780141439518';

String googleJson({int? pageCount, bool withCover = true}) => jsonEncode({
  'items': [
    {
      'volumeInfo': {
        'title': 'Pride and Prejudice',
        'authors': ['Jane Austen'],
        'pageCount': ?pageCount,
        if (withCover)
          'imageLinks': {
            'thumbnail':
                'http://books.google.com/x?id=1&img=1&zoom=1&edge=curl',
          },
      },
    },
  ],
});

final openLibJson = jsonEncode({
  'ISBN:$isbn': {
    'title': 'Pride and Prejudice',
    'authors': [
      {'name': 'Jane Austen'},
    ],
    'number_of_pages': 480,
    'cover': {'medium': 'https://covers.openlibrary.org/b/id/1-M.jpg'},
  },
});

BookLookupService serviceWith(
  http.Response Function(Uri) google,
  http.Response Function(Uri) openLib,
) {
  return BookLookupService(
    client: MockClient(
      (req) async =>
          req.url.host.contains('google') ? google(req.url) : openLib(req.url),
    ),
  );
}

void main() {
  test('Google result with page count is used, cover made https', () async {
    var openLibCalled = false;
    final s = serviceWith(
      (_) => http.Response(googleJson(pageCount: 432), 200),
      (_) {
        openLibCalled = true;
        return http.Response('{}', 200);
      },
    );
    final r = await s.lookup(isbn);
    expect(r.status, LookupStatus.found);
    expect(r.info!.title, 'Pride and Prejudice');
    expect(r.info!.totalPages, 432);
    expect(r.info!.coverUrl, startsWith('https://'));
    expect(r.info!.coverUrl, isNot(contains('edge=curl')));
    expect(openLibCalled, isFalse);
  });

  test('missing Google page count is filled from Open Library', () async {
    final s = serviceWith(
      (_) => http.Response(googleJson(), 200),
      (_) => http.Response(openLibJson, 200),
    );
    final r = await s.lookup(isbn);
    expect(r.info!.totalPages, 480);
  });

  test('falls back to Open Library when Google has no items', () async {
    final s = serviceWith(
      (_) => http.Response('{"totalItems":0}', 200),
      (_) => http.Response(openLibJson, 200),
    );
    final r = await s.lookup(isbn);
    expect(r.status, LookupStatus.found);
    expect(r.info!.author, 'Jane Austen');
  });

  test('not found anywhere', () async {
    final s = serviceWith(
      (_) => http.Response('{"totalItems":0}', 200),
      (_) => http.Response('{}', 200),
    );
    expect((await s.lookup(isbn)).status, LookupStatus.notFound);
  });

  test('no internet is reported as offline', () async {
    final s = BookLookupService(
      client: MockClient((_) async => throw const SocketException('no net')),
    );
    expect((await s.lookup(isbn)).status, LookupStatus.offline);
  });
}
