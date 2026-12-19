import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// "Nothing here yet" / "no results" message. One look for every empty or
/// message state (Home, title search, history), replacing four ad-hoc ones.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;

  /// Optional call to action under the message.
  final Widget? action;

  /// Smaller, left-aligned variant for use inside a scrolling page
  /// (e.g. empty history), instead of centred on a whole screen.
  final bool compact;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  if (message != null) ...[
                    const SizedBox(height: Space.xs),
                    Text(message!, style: muted),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xxl),
        child: ConstrainedBox(
          // Comfortable line length on wide screens.
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Decorative: the title says the same thing.
              ExcludeSemantics(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 32, color: scheme.primary),
                ),
              ),
              const SizedBox(height: Space.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                // titleLarge is the serif (Literata) role in this theme.
                style: textTheme.titleLarge,
              ),
              if (message != null) ...[
                const SizedBox(height: Space.sm),
                Text(message!, textAlign: TextAlign.center, style: muted),
              ],
              if (action != null) ...[
                const SizedBox(height: Space.xl),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
