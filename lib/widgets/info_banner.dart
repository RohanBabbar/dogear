import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// What a banner is telling the user. Drives colour and default icon.
enum BannerTone {
  /// Neutral guidance ("From the online listing…"). Forest green.
  info,

  /// Something needs the user's attention but nothing failed
  /// ("Couldn't spot the page number"). Terracotta.
  warning,

  /// Something failed ("No internet connection").
  error,
}

/// Inline message inside a screen's content (not a pop-up snackbar).
/// Replaces the hand-built secondaryContainer cards on Confirm book and
/// Save progress.
class InfoBanner extends StatelessWidget {
  final String message;
  final BannerTone tone;
  final IconData? icon;

  /// Optional button shown under the message, right-aligned
  /// (e.g. "Search by title").
  final Widget? action;

  const InfoBanner({
    super.key,
    required this.message,
    this.tone = BannerTone.info,
    this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg, accent, defaultIcon) = switch (tone) {
      BannerTone.info => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        scheme.primary,
        Icons.info_outline,
      ),
      BannerTone.warning => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.secondary,
        Icons.error_outline,
      ),
      BannerTone.error => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        scheme.error,
        Icons.cloud_off_outlined,
      ),
    };

    return Semantics(
      container: true,
      // Warnings/errors are announced by screen readers when they appear.
      liveRegion: tone != BannerTone.info,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: Radii.controlBorder,
          // Terracotta (warning) and red (error) fills are close in light
          // mode; the border makes "something failed" unmistakable.
          border: tone == BannerTone.error
              ? Border.all(color: scheme.error)
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.md,
            Space.lg,
            Space.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon ?? defaultIcon, size: 20, color: accent),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: fg),
                    ),
                  ),
                ],
              ),
              if (action != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButtonTheme(
                    data: TextButtonThemeData(
                      style: TextButton.styleFrom(foregroundColor: fg),
                    ),
                    child: action!,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
