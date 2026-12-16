import 'package:material_ui/material_ui.dart';

import '../models/book.dart';

/// Progress bar plus "p. X / Y". Shared by Home and Book detail.
class BookProgress extends StatelessWidget {
  final Book book;
  const BookProgress({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(
          value: book.progress,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
        const SizedBox(height: 4),
        Text(
          book.status == BookStatus.finished
              ? 'Finished · ${book.totalPages} pages'
              : 'p. ${book.currentPage} / ${book.totalPages}'
                    ' · ${(book.progress * 100).round()}%',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}
