import 'package:material_ui/material_ui.dart';

import '../models/session.dart';
import '../services/left_off.dart';

/// "Where you left off": the last sentence(s) from the most recent snap plus
/// the user's note. Computed on the fly from stored OCR text (no network,
/// no extra DB column, works for sessions saved before this existed).
class LeftOffCard extends StatelessWidget {
  final Session? latest;
  const LeftOffCard({super.key, required this.latest});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final s = latest;

    final List<Widget> body;
    if (s == null) {
      body = [
        Text(
          'Snap the page you stopped on to see it here.',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
      ];
    } else {
      final snippet = LeftOff.fromPageText(s.pageText);
      final note = s.note;
      final hasNote = note != null && note.isNotEmpty;
      // Unreadable text: show the note alone, or just the page. Garbled
      // OCR would be worse than nothing.
      body = [
        if (snippet != null)
          Text(
            '“$snippet”',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        if (snippet != null && hasNote) const SizedBox(height: 8),
        if (hasNote)
          Text('Your note: $note', style: theme.textTheme.bodyMedium),
        if (snippet == null && !hasNote)
          Text(
            'You stopped on p. ${s.page}.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
      ];
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bookmark_outline,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  s == null
                      ? 'Where you left off'
                      : 'Where you left off · p. ${s.page}',
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...body,
          ],
        ),
      ),
    );
  }
}
