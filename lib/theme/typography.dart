import 'package:material_ui/material_ui.dart';

/// Type hierarchy.
///
/// - **Literata** (serif, designed for long-form reading): display and
///   headline roles, the app-bar title, and the editorial styles below
///   (book titles, quotes). This is the "journal" voice.
/// - **Inter** (sans): every functional role: titleMedium/Small, body, labels,
///   buttons, fields. This is the "tool" voice.
///
/// Sizes follow the Material 3 scale, so system font-size settings scale them
/// the same way. Colours are left unset here; ThemeData fills them from the
/// colour scheme (charcoal on ivory, ivory on charcoal in dark mode).
abstract final class AppFonts {
  static const serif = 'Literata';
  static const sans = 'Inter';
}

abstract final class AppTypography {
  static const _serif = AppFonts.serif;
  static const _sans = AppFonts.sans;

  static const textTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: _serif,
      fontSize: 57,
      height: 64 / 57,
      fontWeight: FontWeight.w400,
      letterSpacing: -0.25,
    ),
    displayMedium: TextStyle(
      fontFamily: _serif,
      fontSize: 45,
      height: 52 / 45,
      fontWeight: FontWeight.w400,
    ),
    displaySmall: TextStyle(
      fontFamily: _serif,
      fontSize: 36,
      height: 44 / 36,
      fontWeight: FontWeight.w400,
    ),
    headlineLarge: TextStyle(
      fontFamily: _serif,
      fontSize: 32,
      height: 40 / 32,
      fontWeight: FontWeight.w500,
    ),
    headlineMedium: TextStyle(
      fontFamily: _serif,
      fontSize: 28,
      height: 36 / 28,
      fontWeight: FontWeight.w500,
    ),
    headlineSmall: TextStyle(
      fontFamily: _serif,
      fontSize: 24,
      height: 32 / 24,
      fontWeight: FontWeight.w500,
    ),
    // App-bar titles and dialog titles: serif, the editorial "masthead".
    titleLarge: TextStyle(
      fontFamily: _serif,
      fontSize: 22,
      height: 28 / 22,
      fontWeight: FontWeight.w500,
    ),
    titleMedium: TextStyle(
      fontFamily: _sans,
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    titleSmall: TextStyle(
      fontFamily: _sans,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    bodyLarge: TextStyle(
      fontFamily: _sans,
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.15,
    ),
    bodyMedium: TextStyle(
      fontFamily: _sans,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.15,
    ),
    bodySmall: TextStyle(
      fontFamily: _sans,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.3,
    ),
    labelLarge: TextStyle(
      fontFamily: _sans,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
    ),
    labelMedium: TextStyle(
      fontFamily: _sans,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.4,
    ),
    labelSmall: TextStyle(
      fontFamily: _sans,
      fontSize: 11,
      height: 16 / 11,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.5,
    ),
  );
}

/// Editorial styles that have no Material role. Read with
/// `EditorialText.of(context).bookTitle` etc. Colours are already applied.
@immutable
class EditorialText extends ThemeExtension<EditorialText> {
  /// Book title on its detail page.
  final TextStyle bookTitleLarge;

  /// Book title in lists and cards.
  final TextStyle bookTitle;

  /// Short quoted passage from the page ("Where you left off"). Upright, not
  /// italic: italics tire the eye past a line or two.
  final TextStyle quote;

  /// Small caps-style section label ("HISTORY"). Use with [SectionHeader].
  final TextStyle eyebrow;

  /// Author / byline under a book title.
  final TextStyle byline;

  const EditorialText({
    required this.bookTitleLarge,
    required this.bookTitle,
    required this.quote,
    required this.eyebrow,
    required this.byline,
  });

  factory EditorialText.forScheme(ColorScheme scheme) => EditorialText(
    bookTitleLarge: TextStyle(
      fontFamily: AppFonts.serif,
      fontSize: 26,
      height: 32 / 26,
      fontWeight: FontWeight.w500,
      color: scheme.onSurface,
    ),
    bookTitle: TextStyle(
      fontFamily: AppFonts.serif,
      fontSize: 18,
      height: 24 / 18,
      fontWeight: FontWeight.w500,
      color: scheme.onSurface,
    ),
    quote: TextStyle(
      fontFamily: AppFonts.serif,
      fontSize: 16,
      height: 26 / 16,
      fontWeight: FontWeight.w400,
      color: scheme.onSurface,
    ),
    eyebrow: TextStyle(
      fontFamily: AppFonts.sans,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.2,
      color: scheme.onSurfaceVariant,
    ),
    byline: TextStyle(
      fontFamily: AppFonts.sans,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.15,
      color: scheme.onSurfaceVariant,
    ),
  );

  /// Falls back to styles built from the current colour scheme when the
  /// app theme isn't installed (e.g. a widget test with a bare MaterialApp).
  static EditorialText of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<EditorialText>() ??
        EditorialText.forScheme(theme.colorScheme);
  }

  @override
  EditorialText copyWith({
    TextStyle? bookTitleLarge,
    TextStyle? bookTitle,
    TextStyle? quote,
    TextStyle? eyebrow,
    TextStyle? byline,
  }) => EditorialText(
    bookTitleLarge: bookTitleLarge ?? this.bookTitleLarge,
    bookTitle: bookTitle ?? this.bookTitle,
    quote: quote ?? this.quote,
    eyebrow: eyebrow ?? this.eyebrow,
    byline: byline ?? this.byline,
  );

  @override
  EditorialText lerp(EditorialText? other, double t) {
    if (other == null) return this;
    return EditorialText(
      bookTitleLarge: TextStyle.lerp(bookTitleLarge, other.bookTitleLarge, t)!,
      bookTitle: TextStyle.lerp(bookTitle, other.bookTitle, t)!,
      quote: TextStyle.lerp(quote, other.quote, t)!,
      eyebrow: TextStyle.lerp(eyebrow, other.eyebrow, t)!,
      byline: TextStyle.lerp(byline, other.byline, t)!,
    );
  }
}
