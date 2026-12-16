import 'package:material_ui/material_ui.dart';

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
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: width,
        height: height,
        child: url == null || url.isEmpty
            ? _placeholder(context)
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (context, _, _) => _placeholder(context),
                // Show the placeholder until the first frame arrives, so slow
                // networks show the title instead of an empty box.
                frameBuilder: (context, child, frame, wasSyncLoaded) =>
                    (frame == null && !wasSyncLoaded)
                    ? _placeholder(context)
                    : child,
              ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.primaryContainer,
      padding: const EdgeInsets.all(4),
      alignment: Alignment.center,
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: scheme.onPrimaryContainer,
          fontSize: width / 6,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
