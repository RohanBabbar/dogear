import 'package:material_ui/material_ui.dart';

import '../models/book.dart';
import '../theme/tokens.dart';

/// Progress bar plus "p. X / Y". Shared by Home and Book detail.
/// Bar height, colours and rounding come from the theme
/// (`progressIndicatorTheme` in app_theme.dart).
class BookProgress extends StatelessWidget {
  final Book book;
  const BookProgress({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(value: book.progress),
        const SizedBox(height: Space.xs),
        Text(
          book.status == BookStatus.finished
              ? 'Finished · ${book.totalPages} pages'
              : 'p. ${book.currentPage} / ${book.totalPages}'
                    ' · ${(book.progress * 100).round()}%',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            // Equal-width digits so "p. 66" → "p. 117" doesn't jiggle.
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
