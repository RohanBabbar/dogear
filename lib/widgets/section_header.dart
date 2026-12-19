import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Small uppercase label that opens a section ("HISTORY",
/// "WHERE YOU LEFT OFF"). Gives every section the same editorial heading.
class SectionHeader extends StatelessWidget {
  final String title;

  /// Optional text or button on the right (e.g. "p. 66").
  final Widget? trailing;

  const SectionHeader(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title.toUpperCase(),
                style: EditorialText.of(context).eyebrow,
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
