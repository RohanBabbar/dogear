// One-tap "Snap page" from Home, end to end on a device or emulator: the
// real Home screen, SQLite, SnapConfirmScreen and ML Kit OCR. Only the
// camera is replaced (no one to press the shutter), by a copy of a real page
// photo from the repo. Copy it into the app's private folder first:
//
//   adb push test_assets/page_footer_23.jpg /data/local/tmp/p23.jpg
//   adb shell run-as com.rohanbabbar.pagesnap mkdir -p files/probe
//   adb shell run-as com.rohanbabbar.pagesnap cp /data/local/tmp/p23.jpg files/probe/p23.jpg
//   flutter test integration_test/home_snap_test.dart -d <device>
//
// Deletes all books first. The run uninstalls the app afterwards, which
// deletes the app's data anyway.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:image_picker/image_picker.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/data/app_database.dart';
import 'package:pagesnap/data/book_repository.dart';
import 'package:pagesnap/data/session_repository.dart';
import 'package:pagesnap/models/book.dart';
import 'package:pagesnap/screens/home_screen.dart';
import 'package:pagesnap/screens/snap_confirm_screen.dart';
import 'package:pagesnap/screens/snap_flow.dart';
import 'package:pagesnap/services/cover_cache.dart';
import 'package:pagesnap/theme/app_theme.dart';

const photo = '/data/user/0/com.rohanbabbar.pagesnap/files/probe/p23.jpg';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Book first; // listed first (most recent)
  late Book second;
  final picks = <ImageSource>[];

  setUpAll(() async {
    await AppDatabase.open();
    await CoverCache.init();
  });

  setUp(() async {
    final books = BookRepository();
    for (final b in await books.getAll()) {
      await books.delete(b.id!);
    }
    second = await books.insert(
      Book(
        title: 'Second Book',
        author: 'B',
        totalPages: 300,
        currentPage: 5,
        addedAt: DateTime(2026, 1, 1),
      ),
    );
    first = await books.insert(
      Book(
        title: 'First Book',
        author: 'A',
        totalPages: 300,
        currentPage: 10,
        addedAt: DateTime(2026, 1, 2),
      ),
    );
    picks.clear();
    SnapFlow.resetForTest();
    // The "camera": a fresh copy each time (the save screen deletes the
    // photo after OCR, as it does with real photos).
    SnapFlow.pickPhoto = (source) async {
      picks.add(source);
      final copy = '${Directory.systemTemp.path}/snap_${picks.length}.jpg';
      await File(photo).copy(copy);
      return copy;
    };
  });

  tearDown(SnapFlow.resetForTest);

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
    );
    await tester.pumpAndSettle();
  }

  Finder galleryButtonFor(String title) =>
      find.bySemanticsLabel('Pick from gallery: $title');

  Finder snapButtonFor(String title) =>
      find.bySemanticsLabel('Snap page: $title');

  /// Only what's on the save screen (Home is still underneath while it
  /// slides in, and shows the same titles).
  Finder onSaveScreen(Finder f) =>
      find.descendant(of: find.byType(SnapConfirmScreen), matching: f);

  /// Pumps until [finder] appears (OCR runs on a real background thread).
  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(finder, findsWidgets);
  }

  testWidgets('camera + gallery buttons: labels and 48 dp touch targets', (
    tester,
  ) async {
    expect(File(photo).existsSync(), isTrue, reason: 'see header comment');
    final handle = tester.ensureSemantics();
    await pumpHome(tester);
    expect(snapButtonFor('First Book'), findsOneWidget);
    expect(snapButtonFor('Second Book'), findsOneWidget);
    expect(galleryButtonFor('First Book'), findsOneWidget);
    expect(galleryButtonFor('Second Book'), findsOneWidget);
    for (final button in [
      snapButtonFor('Second Book'),
      galleryButtonFor('Second Book'),
    ]) {
      final size = tester.getSize(button);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('Home → Snap → Save updates that book only, and the widget', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(snapButtonFor('Second Book'));
    await pumpUntil(tester, find.text('Save'));
    expect(picks, [ImageSource.camera]);
    // Real OCR read the page number from the photo; right book shown.
    expect(onSaveScreen(find.text('Second Book')), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '23'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Back on Home, refreshed: progress moved for Second Book only.
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Progress saved'), findsOneWidget);
    expect(find.textContaining('p. 23 / 300'), findsOneWidget);
    expect(find.textContaining('p. 10 / 300'), findsOneWidget);
    expect((await SessionRepository().forBook(second.id!)).single.page, 23);
    expect(await SessionRepository().forBook(first.id!), isEmpty);
    expect((await BookRepository().getById(second.id!))!.currentPage, 23);

    // The home-screen widget got the new progress (it shows the most
    // recently read book, which is now Second Book).
    for (var i = 0; i < 30; i++) {
      if (await HomeWidget.getWidgetData<String>('pages') == 'p. 23 / 300') {
        break;
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await HomeWidget.getWidgetData<String>('book_id'), '${second.id}');
    expect(await HomeWidget.getWidgetData<String>('pages'), 'p. 23 / 300');
  });

  testWidgets('long title at 1.3× text: no overflow, both buttons reachable', (
    tester,
  ) async {
    const long =
        'An Extremely Long Book Title That Keeps Going Well Past Two Lines '
        'Of Text On A Phone';
    await BookRepository().insert(
      Book(
        title: long,
        author: 'An Author With A Fairly Long Name As Well',
        totalPages: 300,
        currentPage: 1,
        addedAt: DateTime(2026, 1, 3),
      ),
    );
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull); // e.g. RenderFlex overflow
    for (final b in [snapButtonFor(long), galleryButtonFor(long)]) {
      expect(b, findsOneWidget);
      expect(tester.getSize(b).height, greaterThanOrEqualTo(48));
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('Home gallery button: that book, gallery source, saved', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(galleryButtonFor('First Book'));
    await pumpUntil(tester, find.text('Save'));
    expect(picks, [ImageSource.gallery]);
    expect(onSaveScreen(find.text('First Book')), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '23'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.textContaining('p. 23 / 300'), findsOneWidget);
    expect((await SessionRepository().forBook(first.id!)).single.page, 23);
    expect(await SessionRepository().forBook(second.id!), isEmpty);
  });

  testWidgets('cancelling the gallery leaves everything unchanged', (
    tester,
  ) async {
    SnapFlow.pickPhoto = (source) async {
      picks.add(source);
      return null;
    };
    await pumpHome(tester);
    await tester.tap(galleryButtonFor('Second Book'));
    await tester.pumpAndSettle();
    expect(picks, [ImageSource.gallery]);
    expect(find.text('Save'), findsNothing);
    expect(await SessionRepository().forBook(second.id!), isEmpty);
  });

  testWidgets('cancelling the camera leaves everything unchanged', (
    tester,
  ) async {
    SnapFlow.pickPhoto = (source) async {
      picks.add(source);
      return null;
    };
    await pumpHome(tester);
    await tester.tap(snapButtonFor('First Book'));
    await tester.pumpAndSettle();
    expect(picks, [ImageSource.camera]);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(find.text('Progress saved'), findsNothing);
    expect(await SessionRepository().forBook(first.id!), isEmpty);
  });

  testWidgets('backing out of the save screen saves nothing', (tester) async {
    await pumpHome(tester);
    await tester.tap(snapButtonFor('First Book'));
    await pumpUntil(tester, find.text('Save'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Progress saved'), findsNothing);
    expect(await SessionRepository().forBook(first.id!), isEmpty);
    expect(find.textContaining('p. 10 / 300'), findsOneWidget);
  });

  testWidgets('Book detail → Snap page still works', (tester) async {
    await pumpHome(tester);
    // .last: the cover placeholder shows the title too.
    await tester.tap(find.text('First Book').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Snap page'));
    await pumpUntil(tester, find.text('Save'));
    expect(find.widgetWithText(TextFormField, '23'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Still on Book detail, refreshed.
    expect(find.text('Snap page'), findsOneWidget);
    expect(find.text('Progress saved'), findsOneWidget);
    expect(find.textContaining('p. 23 / 300'), findsOneWidget);
    expect((await SessionRepository().forBook(first.id!)).single.page, 23);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('p. 23 / 300'), findsOneWidget, reason: 'Home');
  });
}
