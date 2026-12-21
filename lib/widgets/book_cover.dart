import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/cover_cache.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Book cover image, or a coloured placeholder with the title when there's
/// no cover URL, no internet, or the image fails to load.
///
/// With a [bookId], the copy saved on the phone (CoverCache) is used first:
/// it shows instantly and offline. Without one (books not saved yet, e.g.
/// title search results) the cover comes from [coverUrl] as before.
class BookCover extends StatelessWidget {
  final String? coverUrl;
  final String title;
  final double width;
  final int? bookId;

  const BookCover({
    super.key,
    required this.coverUrl,
    required this.title,
    this.width = 56,
    this.bookId,
  });

  @override
  Widget build(BuildContext context) {
    final height = width * 1.5; // typical book proportions
    final cached = CoverCache.cachedFile(bookId);
    // Decorative: the title is always shown as text next to the cover, so
    // screen readers would otherwise read it twice.
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.cover),
        child: SizedBox(
          width: width,
          height: height,
          child: cached == null
              ? _network(context)
              : Image.file(
                  cached,
                  fit: BoxFit.cover,
                  // A saved file that won't decode (corrupt): delete it so
                  // the next refresh downloads it again; use the network now.
                  errorBuilder: (context, _, _) {
                    unawaited(CoverCache.discard(bookId!));
                    return _network(context);
                  },
                  frameBuilder: _untilLoaded,
                ),
        ),
      ),
    );
  }

  Widget _network(BuildContext context) {
    final url = coverUrl;
    if (url == null || url.isEmpty) return _placeholder(context);
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (context, _, _) => _placeholder(context),
      frameBuilder: _untilLoaded,
    );
  }

  // Show the placeholder until the first frame arrives, so slow networks
  // show the title instead of an empty box.
  Widget _untilLoaded(
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSyncLoaded,
  ) => (frame == null && !wasSyncLoaded) ? _placeholder(context) : child;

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
