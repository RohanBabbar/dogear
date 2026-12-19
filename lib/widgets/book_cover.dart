import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Book cover image, or a coloured placeholder with the title when there's
/// no cover URL, no internet, or the image fails to load.
class BookCover extends StatelessWidget {
  final String? coverUrl;
  final String title;
  final double width;

  const BookCover({
    super.key,
    required this.coverUrl,
    required this.title,
    this.width = 56,
  });

  @override
  Widget build(BuildContext context) {
    final height = width * 1.5; // typical book proportions
    final url = coverUrl;
    // Decorative: the title is always shown as text next to the cover, so
    // screen readers would otherwise read it twice.
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.cover),
        child: SizedBox(
          width: width,
          height: height,
          child: url == null || url.isEmpty
              ? _placeholder(context)
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (context, _, _) => _placeholder(context),
                  // Show the placeholder until the first frame arrives, so
                  // slow networks show the title instead of an empty box.
                  frameBuilder: (context, child, frame, wasSyncLoaded) =>
                      (frame == null && !wasSyncLoaded)
                      ? _placeholder(context)
                      : child,
                ),
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    // Pick a theme style that fits the cover size (thumbnail → detail page),
    // set in the serif like every other book title.
    final base = width < 72
        ? textTheme.labelSmall
        : width < 104
        ? textTheme.labelLarge
        : EditorialText.of(context).bookTitle;
    return Container(
      color: scheme.primaryContainer,
      padding: const EdgeInsets.all(Space.xs),
      alignment: Alignment.center,
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        // The box has a fixed size, so large system text would only cut the
        // title off; it's decorative (the real title is next to it).
        textScaler: TextScaler.noScaling,
        style: base?.copyWith(
          fontFamily: AppFonts.serif,
          color: scheme.onPrimaryContainer,
          // Tighter than body text so a typical title fits a thumbnail.
          height: 1.2,
        ),
      ),
    );
  }
}
