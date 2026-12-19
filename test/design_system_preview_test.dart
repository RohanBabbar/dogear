// Renders the design system (tokens + components, light and dark side by side)
// to PNGs in test/goldens/, for design review and as a visual regression check.
//
// Regenerate after an intentional design change:
//   flutter test test/design_system_preview_test.dart --update-goldens
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/models/book.dart';
import 'package:pagesnap/theme/app_theme.dart';
import 'package:pagesnap/theme/tokens.dart';
import 'package:pagesnap/theme/typography.dart';
import 'package:pagesnap/widgets/book_cover.dart';
import 'package:pagesnap/widgets/book_progress.dart';
import 'package:pagesnap/widgets/empty_state.dart';
import 'package:pagesnap/widgets/info_banner.dart';
import 'package:pagesnap/widgets/section_header.dart';

/// Tests use a placeholder font by default; load the real bundled fonts
/// (Literata, Inter, Material Icons) so the PNGs show the actual design.
Future<void> _loadFonts() async {
  final manifest =
      json.decode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

const _columnWidth = 412.0; // a typical phone width in dp

Future<void> _render(
  WidgetTester tester,
  String name,
  double height,
  Widget Function() page,
) async {
  // flutter_test draws shadows as hard outlines by default; show real ones.
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(_columnWidth * 2 * 2, height * 2);
  addTearDown(tester.view.reset);
  Widget column(ThemeData theme) => SizedBox(
    width: _columnWidth,
    child: Theme(
      data: theme,
      child: Builder(
        builder: (context) => Material(
          color: Theme.of(context).colorScheme.surface,
          child: page(),
        ),
      ),
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: RepaintBoundary(
        key: const Key('preview'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [column(AppTheme.light), column(AppTheme.dark)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(
    find.byKey(const Key('preview')),
    matchesGoldenFile('goldens/$name.png'),
  );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
    child: SectionHeader(text),
  );
}

// ---------------------------------------------------------------- tokens page

class _TokensPage extends StatelessWidget {
  const _TokensPage();

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final ed = EditorialText.of(context);
    final swatches = <(String, Color, Color)>[
      ('surface', s.surface, s.onSurface),
      ('container low', s.surfaceContainerLow, s.onSurface),
      ('container high', s.surfaceContainerHigh, s.onSurface),
      ('primary', s.primary, s.onPrimary),
      ('primary cont.', s.primaryContainer, s.onPrimaryContainer),
      ('secondary', s.secondary, s.onSecondary),
      ('secondary cont.', s.secondaryContainer, s.onSecondaryContainer),
      ('on surface', s.onSurface, s.surface),
      ('on surf. variant', s.onSurfaceVariant, s.surface),
      ('outline', s.outline, s.surface),
      ('outline variant', s.outlineVariant, s.onSurface),
      ('error', s.error, s.onError),
    ];
    String hex(Color c) =>
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.brightness == Brightness.light ? 'Light' : 'Dark',
            style: t.headlineMedium,
          ),
          const _Label('Colour'),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: Space.sm,
            crossAxisSpacing: Space.sm,
            childAspectRatio: 1.45,
            children: [
              for (final (name, bg, fg) in swatches)
                Container(
                  padding: const EdgeInsets.all(Space.sm),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: Radii.controlBorder,
                    border: Border.all(color: s.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(name, style: t.labelMedium?.copyWith(color: fg)),
                      Text(hex(bg), style: t.labelSmall?.copyWith(color: fg)),
                    ],
                  ),
                ),
            ],
          ),
          const _Label('Editorial · Literata'),
          Text('The Picture of Dorian Gray', style: ed.bookTitleLarge),
          Text('Oscar Wilde', style: ed.byline),
          const SizedBox(height: Space.sm),
          Text('Book title in a list', style: ed.bookTitle),
          const SizedBox(height: Space.sm),
          Text(
            '“He could not run such a risk of discovery again.”',
            style: ed.quote,
          ),
          const SizedBox(height: Space.sm),
          Text('Headline small 24', style: t.headlineSmall),
          Text('Title large 22 · app bar', style: t.titleLarge),
          const _Label('Functional · Inter'),
          Text('Title medium 16 · semibold', style: t.titleMedium),
          Text('Title small 14 · semibold', style: t.titleSmall),
          Text('Body large 16 · form text and lists', style: t.bodyLarge),
          Text('Body medium 14 · default text', style: t.bodyMedium),
          Text('Body small 12 · captions, p. 66 / 246', style: t.bodySmall),
          Text('LABEL LARGE 14 · buttons', style: t.labelLarge),
          const _Label('Spacing · 4 8 12 16 24 32'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final v in [
                Space.xs,
                Space.sm,
                Space.md,
                Space.lg,
                Space.xl,
                Space.xxl,
              ]) ...[
                Container(width: v, height: v, color: s.secondary),
                const SizedBox(width: Space.md),
              ],
            ],
          ),
          const _Label('Radius · 12 controls · 16 containers · 4 covers'),
          Row(
            children: [
              for (final (r, w) in [
                (Radii.control, 72.0),
                (Radii.container, 72.0),
                (Radii.cover, 40.0),
              ]) ...[
                Container(
                  width: w,
                  height: 56,
                  decoration: BoxDecoration(
                    color: s.surfaceContainerHigh,
                    border: Border.all(color: s.outline),
                    borderRadius: BorderRadius.circular(r),
                  ),
                ),
                const SizedBox(width: Space.lg),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ components page

class _ComponentsPage extends StatelessWidget {
  const _ComponentsPage();

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final ed = EditorialText.of(context);
    final book = Book(
      title: 'The Picture of Dorian Gray',
      author: 'Oscar Wilde',
      totalPages: 246,
      currentPage: 66,
      addedAt: DateTime(2026),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBar(
          title: const Text('PageSnap'),
          automaticallyImplyLeading: false,
          actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert))],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Book row as Home would show it with the new theme.
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Row(
                    children: [
                      BookCover(coverUrl: null, title: book.title),
                      const SizedBox(width: Space.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(book.title, style: ed.bookTitle),
                            Text(book.author, style: ed.byline),
                            const SizedBox(height: Space.md),
                            BookProgress(book: book),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              // "Where you left off" with the new quote style.
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeader(
                        'Where you left off',
                        trailing: Text(
                          'p. 117',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: s.secondary),
                        ),
                      ),
                      Text(
                        '“He could not run such a risk of discovery again. '
                        'It had been mad of him to have allowed the thing to '
                        'remain, even for an hour…”',
                        style: ed.quote,
                      ),
                    ],
                  ),
                ),
              ),
              const _Label('Buttons'),
              FilledButton.icon(
                style: AppTheme.prominentButton(context),
                onPressed: () {},
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Snap page'),
              ),
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Pick from gallery'),
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(onPressed: () {}, child: const Text('Save')),
                  FilledButton.tonal(onPressed: () {}, child: const Text('Tonal')),
                  TextButton(onPressed: () {}, child: const Text('Cancel')),
                  FloatingActionButton.extended(
                    heroTag: null,
                    onPressed: () {},
                    icon: const Icon(Icons.add),
                    label: const Text('Add book'),
                  ),
                ],
              ),
              const _Label('Text fields'),
              const TextField(
                decoration: InputDecoration(
                  labelText: 'Title',
                  hintText: 'Book title',
                ),
              ),
              const SizedBox(height: Space.md),
              InputDecorator(
                isFocused: true,
                decoration: const InputDecoration(
                  labelText: 'Page',
                  suffixText: '/ 246',
                  helperText: 'Detected from the photo. Edit if wrong.',
                ),
                child: Text('66', style: Theme.of(context).textTheme.bodyLarge),
              ),
              const SizedBox(height: Space.md),
              const TextField(
                decoration: InputDecoration(
                  labelText: 'Total pages',
                  errorText: "You're already on page 66",
                ),
              ),
              const _Label('Banners'),
              const InfoBanner(
                message:
                    'From the online listing; check the last numbered page of your copy.',
              ),
              const SizedBox(height: Space.sm),
              InfoBanner(
                tone: BannerTone.warning,
                message: "Couldn't spot the page number. Please type it in.",
                action: TextButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.search),
                  label: const Text('Search by title'),
                ),
              ),
              const SizedBox(height: Space.sm),
              const InfoBanner(
                tone: BannerTone.error,
                message: 'No internet connection. Enter the details manually.',
              ),
              const _Label('Empty states'),
              Card(
                child: EmptyState(
                  icon: Icons.menu_book_outlined,
                  title: 'No books yet',
                  message:
                      'Tap “Add book” and scan the barcode on the back of the book you’re reading.',
                  action: FilledButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.add),
                    label: const Text('Add book'),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              const EmptyState(
                compact: true,
                icon: Icons.history,
                title: 'No pages snapped yet',
                message: 'Snap the page you stopped on to start your history.',
              ),
              const _Label('Dialog'),
              AlertDialog(
                insetPadding: EdgeInsets.zero,
                title: const Text('Delete book?'),
                content: const Text(
                  '“The Picture of Dorian Gray” and its 2 saved sessions will be removed.',
                ),
                actions: [
                  TextButton(onPressed: () {}, child: const Text('Cancel')),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: s.error,
                      foregroundColor: s.onError,
                    ),
                    onPressed: () {},
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('design system: tokens', (tester) async {
    await _render(tester, 'design_tokens', 1180, () => const _TokensPage());
  });

  testWidgets('design system: components', (tester) async {
    await _render(
      tester,
      'design_components',
      1960,
      () => const _ComponentsPage(),
    );
  });
}
