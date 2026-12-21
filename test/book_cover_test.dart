import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/services/cover_cache.dart';
import 'package:pagesnap/theme/app_theme.dart';
import 'package:pagesnap/widgets/book_cover.dart';

/// A real, decodable JPEG from the repo's test photos.
Future<List<int>> realJpeg() =>
    File('test_assets/page_footer_23.jpg').readAsBytes();

Widget wrap(Widget child) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  late Directory dir;

  setUp(() async {
    CoverCache.resetForTest();
    dir = await Directory.systemTemp.createTemp('book_cover_test');
    await CoverCache.init(dir: dir);
  });

  tearDown(() async {
    CoverCache.resetForTest();
    await dir.delete(recursive: true);
  });

  File coverFile(int id) => File('${dir.path}/covers/$id.jpg');

  ImageProvider? shownProvider(WidgetTester tester) {
    final images = tester.widgetList<Image>(find.byType(Image));
    return images.isEmpty ? null : images.first.image;
  }

  testWidgets('saved cover: shown from the file, no network', (tester) async {
    await tester.runAsync(() async {
      await coverFile(1).create(recursive: true);
      await coverFile(1).writeAsBytes(await realJpeg());
    });
    await tester.pumpWidget(
      wrap(
        const BookCover(
          coverUrl: 'https://x/1.jpg',
          title: 'Dorian',
          bookId: 1,
        ),
      ),
    );
    expect(shownProvider(tester), isA<FileImage>());
  });

  testWidgets('no saved cover: falls back to the network image', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const BookCover(
          coverUrl: 'https://x/1.jpg',
          title: 'Dorian',
          bookId: 1,
        ),
      ),
    );
    expect(shownProvider(tester), isA<NetworkImage>());
  });

  testWidgets('no bookId (e.g. title search): network as before', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await coverFile(1).create(recursive: true);
      await coverFile(1).writeAsBytes(await realJpeg());
    });
    await tester.pumpWidget(
      wrap(const BookCover(coverUrl: 'https://x/1.jpg', title: 'Dorian')),
    );
    expect(shownProvider(tester), isA<NetworkImage>());
  });

  testWidgets('no saved cover and no URL: title placeholder', (tester) async {
    await tester.pumpWidget(
      wrap(const BookCover(coverUrl: null, title: 'Dorian', bookId: 1)),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.text('Dorian'), findsOneWidget);
  });

  testWidgets('corrupted saved cover: network fallback, file discarded', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await coverFile(1).create(recursive: true);
      // JPEG signature, but garbage after it: passes the size check, fails decoding.
      await coverFile(1)
          .writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(3000, 7)]);
    });
    // Real file read + decode must run outside the fake test clock.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        wrap(
          const BookCover(
            coverUrl: 'https://x/1.jpg',
            title: 'Dorian',
            bookId: 1,
          ),
        ),
      );
      expect(shownProvider(tester), isA<FileImage>());
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump(); // rebuild with the decode error
    expect(
      tester.widgetList<Image>(find.byType(Image)).map((i) => i.image),
      contains(isA<NetworkImage>()),
    );
    // discard() was started from the error builder; let its file I/O finish.
    for (var i = 0; i < 5 && coverFile(1).existsSync(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(
      coverFile(1).existsSync(),
      isFalse,
      reason: 'next refresh re-downloads',
    );
  });
}
