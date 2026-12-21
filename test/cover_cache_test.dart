import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pagesnap/models/book.dart';
import 'package:pagesnap/services/cover_cache.dart';

/// A fake "JPEG": correct signature, big enough to count as a real cover.
Uint8List jpeg(int seed, {int size = 4000}) {
  final b = Uint8List(size);
  b.setAll(0, [0xFF, 0xD8, 0xFF, 0xE0]);
  for (var i = 4; i < size; i++) {
    b[i] = (i * 31 + seed) & 0xFF;
  }
  return b;
}

Book book(int id, {bool hasCover = true}) => Book(
  id: id,
  title: 'Book $id',
  author: '',
  coverUrl: hasCover ? 'https://covers.example/$id.jpg' : null,
  totalPages: 100,
  addedAt: DateTime(2026),
);

void main() {
  late Directory dir;

  setUp(() async {
    CoverCache.resetForTest();
    dir = await Directory.systemTemp.createTemp('cover_cache_test');
    await CoverCache.init(dir: dir);
  });

  tearDown(() async {
    CoverCache.resetForTest();
    await dir.delete(recursive: true);
  });

  File coverFile(int id) => File('${dir.path}/covers/$id.jpg');

  /// Counts requests per URL; serves a distinct image per book id.
  MockClient server(Map<String, int> hits, {int status = 200}) =>
      MockClient((req) async {
        hits.update(req.url.toString(), (n) => n + 1, ifAbsent: () => 1);
        final id = int.parse(req.url.pathSegments.last.split('.').first);
        return http.Response.bytes(status == 200 ? jpeg(id) : [], status);
      });

  test('cachedFile: null when nothing is saved, the file when it is', () async {
    expect(CoverCache.cachedFile(1), isNull);
    expect(CoverCache.cachedFile(null), isNull);
    await coverFile(1).create(recursive: true);
    await coverFile(1).writeAsBytes(jpeg(1));
    expect(CoverCache.cachedFile(1)?.path, coverFile(1).path);
  });

  test(
    'cachedFile: ignores a too-small (truncated/placeholder) file',
    () async {
      await coverFile(1).create(recursive: true);
      await coverFile(1).writeAsBytes(jpeg(1, size: 200));
      expect(CoverCache.cachedFile(1), isNull);
    },
  );

  test('ensure downloads once, then reuses the saved file', () async {
    final hits = <String, int>{};
    final c = server(hits);
    final path = await CoverCache.ensure(book(1), client: c);
    expect(path, coverFile(1).path);
    expect(await coverFile(1).readAsBytes(), jpeg(1));
    expect(await CoverCache.ensure(book(1), client: c), path);
    expect(hits.values.single, 1, reason: 'no second download');
    expect(File('${coverFile(1).path}.tmp').existsSync(), isFalse);
  });

  test(
    'failed download (offline) returns null, and the next call retries',
    () async {
      final offline = MockClient(
        (_) async => throw const SocketException('offline'),
      );
      expect(await CoverCache.ensure(book(1), client: offline), isNull);
      expect(coverFile(1).existsSync(), isFalse);

      final serverError = MockClient((_) async => http.Response('', 503));
      expect(await CoverCache.ensure(book(1), client: serverError), isNull);

      final hits = <String, int>{};
      expect(
        await CoverCache.ensure(book(1), client: server(hits)),
        coverFile(1).path,
      );
      expect(hits.values.single, 1);
    },
  );

  test(
    'server has no cover (404 / tiny GIF): remembered, not re-asked',
    () async {
      var calls = 0;
      final noCover = MockClient((_) async {
        calls++;
        return http.Response.bytes([0x47, 0x49, 0x46, 0x38, 0x39, 0x61], 200);
      });
      expect(await CoverCache.ensure(book(1), client: noCover), isNull);
      expect(await CoverCache.ensure(book(1), client: noCover), isNull);
      expect(calls, 1);
      expect(CoverCache.cachedFile(1), isNull);
    },
  );

  test('an HTML error page served as 200 is not saved as a cover', () async {
    final html = MockClient(
      (_) async => http.Response('<html>${'x' * 2000}</html>', 200),
    );
    expect(await CoverCache.ensure(book(1), client: html), isNull);
    expect(coverFile(1).existsSync(), isFalse);
  });

  test('a corrupted saved file is replaced by a fresh download', () async {
    await coverFile(1).create(recursive: true);
    await coverFile(1).writeAsBytes(List.filled(3000, 0x41)); // not an image
    final hits = <String, int>{};
    expect(
      await CoverCache.ensure(book(1), client: server(hits)),
      coverFile(1).path,
    );
    expect(await coverFile(1).readAsBytes(), jpeg(1));
  });

  test('discard removes the saved file so it is downloaded again', () async {
    final hits = <String, int>{};
    await CoverCache.ensure(book(1), client: server(hits));
    await CoverCache.discard(1);
    expect(CoverCache.cachedFile(1), isNull);
    await CoverCache.ensure(book(1), client: server(hits));
    expect(hits.values.single, 2);
  });

  test('concurrent ensure calls for one book share one download', () async {
    final gate = Completer<void>();
    var calls = 0;
    final slow = MockClient((_) async {
      calls++;
      await gate.future;
      return http.Response.bytes(jpeg(1), 200);
    });
    final a = CoverCache.ensure(book(1), client: slow);
    final b = CoverCache.ensure(book(1), client: slow);
    gate.complete();
    expect(await a, coverFile(1).path);
    expect(await b, coverFile(1).path);
    expect(calls, 1);
  });

  test('delete removes the cover and the "no cover" marker', () async {
    final hits = <String, int>{};
    await CoverCache.ensure(book(1), client: server(hits));
    await CoverCache.delete(1);
    expect(coverFile(1).existsSync(), isFalse);

    await CoverCache.ensure(
      book(2),
      client: MockClient((_) async => http.Response('', 404)),
    );
    expect(File('${dir.path}/covers/2.none').existsSync(), isTrue);
    await CoverCache.delete(2);
    expect(File('${dir.path}/covers/2.none').existsSync(), isFalse);
  });

  test(
    'a download that finishes after the book was deleted is not saved',
    () async {
      final gate = Completer<void>();
      final slow = MockClient((_) async {
        await gate.future;
        return http.Response.bytes(jpeg(1), 200);
      });
      final pending = CoverCache.ensure(book(1), client: slow);
      await Future<void>.delayed(Duration.zero);
      await CoverCache.delete(1);
      gate.complete();
      expect(await pending, isNull);
      expect(coverFile(1).existsSync(), isFalse);
    },
  );

  test('ensureAll caches every book, each with its own cover', () async {
    final hits = <String, int>{};
    final c = server(hits);
    final books = [book(1), book(2), book(3), book(4, hasCover: false)];
    await CoverCache.ensureAll(books, client: c);
    for (final id in [1, 2, 3]) {
      expect(await coverFile(id).readAsBytes(), jpeg(id), reason: 'book $id');
    }
    expect(hits.length, 3);
    // Second sweep (e.g. next app start): nothing downloaded again.
    await CoverCache.ensureAll(books, client: c);
    expect(hits.values.every((n) => n == 1), isTrue);
  });

  test(
    'ensureAll while a sweep runs: newest list is swept afterwards',
    () async {
      final hits = <String, int>{};
      final c = server(hits);
      final first = CoverCache.ensureAll([book(1)], client: c);
      final second = CoverCache.ensureAll([book(1), book(2)], client: c);
      await Future.wait([first, second]);
      expect(coverFile(2).existsSync(), isTrue);
      expect(hits['https://covers.example/1.jpg'], 1);
    },
  );
}
