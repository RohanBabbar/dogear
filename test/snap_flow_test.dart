import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/models/book.dart';
import 'package:pagesnap/screens/snap_flow.dart';

Book book(int id) => Book(
  id: id,
  title: 'Book $id',
  author: '',
  totalPages: 300,
  currentPage: 10 * id,
  addedAt: DateTime(2026),
);

/// Stand-in for SnapConfirmScreen: shows which book it got, and pops
/// true ("Save") or false ("Back").
class FakeConfirm extends StatelessWidget {
  final Book book;
  final String path;
  const FakeConfirm(this.book, this.path, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text('confirm ${book.id} p${book.currentPage} $path'),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Save'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Back'),
        ),
      ],
    ),
  );
}

void main() {
  final results = <bool>[];
  final sources = <ImageSource>[];
  final loaded = <int>[];
  late Map<int, Book> db;

  setUp(() {
    results.clear();
    sources.clear();
    loaded.clear();
    db = {1: book(1), 2: book(2), 3: book(3)};
    SnapFlow.resetForTest();
    SnapFlow.pickPhoto = (source) async {
      sources.add(source);
      return '/tmp/photo.jpg';
    };
    SnapFlow.loadBook = (id) async {
      loaded.add(id);
      return db[id];
    };
    SnapFlow.confirmScreen = (b, path) => FakeConfirm(b, path);
  });

  tearDown(SnapFlow.resetForTest);

  /// One "Snap" button per book, like the Home rows.
  Future<void> pumpHost(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              for (final id in [1, 2, 3])
                TextButton(
                  onPressed: () async => results.add(
                    await SnapFlow.run(context, id, ImageSource.camera),
                  ),
                  child: Text('Snap $id'),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  testWidgets('opens the save screen for the tapped book', (tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('Snap 2'));
    await tester.pumpAndSettle();
    expect(sources, [ImageSource.camera]);
    expect(loaded, [2]);
    expect(find.text('confirm 2 p20 /tmp/photo.jpg'), findsOneWidget);
  });

  testWidgets('re-reads the book after the photo (no stale row data)', (
    tester,
  ) async {
    await pumpHost(tester);
    // Progress changed elsewhere (e.g. via the widget) while the list was
    // showing p.20.
    db[2] = book(2).copyWith(currentPage: 99);
    await tester.tap(find.text('Snap 2'));
    await tester.pumpAndSettle();
    expect(find.text('confirm 2 p99 /tmp/photo.jpg'), findsOneWidget);
  });

  testWidgets('save: returns true and says so', (tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('Snap 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(results, [true]);
    expect(find.text('Progress saved'), findsOneWidget);
    expect(find.text('Snap 3'), findsOneWidget, reason: 'back on the list');
  });

  testWidgets('cancelling the camera: nothing opens, nothing saved', (
    tester,
  ) async {
    SnapFlow.pickPhoto = (_) async => null;
    await pumpHost(tester);
    await tester.tap(find.text('Snap 1'));
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(find.byType(FakeConfirm), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(loaded, isEmpty);
  });

  testWidgets('backing out of the save screen: not saved', (tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('Snap 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(find.text('Progress saved'), findsNothing);
  });

  testWidgets('camera fails: message offers the gallery, which works', (
    tester,
  ) async {
    SnapFlow.pickPhoto = (source) async {
      sources.add(source);
      if (source == ImageSource.camera) throw Exception('no camera');
      return '/tmp/gallery.jpg';
    };
    await pumpHost(tester);
    await tester.tap(find.text('Snap 2'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't open the camera."), findsOneWidget);
    await tester.tap(find.text('Pick from gallery'));
    await tester.pumpAndSettle();
    expect(sources, [ImageSource.camera, ImageSource.gallery]);
    expect(find.text('confirm 2 p20 /tmp/gallery.jpg'), findsOneWidget);
  });

  testWidgets('book deleted meanwhile: message, no save screen', (
    tester,
  ) async {
    db.remove(2);
    await pumpHost(tester);
    await tester.tap(find.text('Snap 2'));
    await tester.pumpAndSettle();
    expect(find.byType(FakeConfirm), findsNothing);
    expect(
      find.text('This book is no longer in your library.'),
      findsOneWidget,
    );
    expect(results, [false]);
  });

  testWidgets('a double tap opens the camera once', (tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('Snap 1'));
    await tester.tap(find.text('Snap 1'));
    await tester.pumpAndSettle();
    expect(sources, [ImageSource.camera]);
    expect(find.byType(FakeConfirm), findsOneWidget);
  });
}
