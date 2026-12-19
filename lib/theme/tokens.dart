import 'package:material_ui/material_ui.dart';

/// PageSnap design tokens: the only place raw colours, spacing and radii are
/// written down. Screens use `Theme.of(context).colorScheme.*` and these
/// constants, never hex values or ad-hoc numbers.
///
/// Direction: literary minimalism. Warm ivory paper, forest-green ink,
/// charcoal text, a muted terracotta accent, almost no shadows.

/// Spacing scale (dp). Use these for padding, gaps and margins.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16; // default screen padding and card padding
  static const double xl = 24; // between sections
  static const double xxl = 32; // around empty states / hero content
}

/// Corner radii (dp). 12 for controls, 16 for containers.
abstract final class Radii {
  /// Buttons, text fields, banners, menus, snackbars.
  static const double control = 12;

  /// Cards, dialogs, sheets, FAB.
  static const double container = 16;

  /// Book covers only: printed covers have near-square corners, and a 12 dp
  /// radius on a 56 dp-wide thumbnail looks like an app icon, not a book.
  static const double cover = 4;

  static const controlBorder = BorderRadius.all(Radius.circular(control));
  static const containerBorder = BorderRadius.all(Radius.circular(container));
}

/// Colour tokens as Material 3 colour schemes. Every text/background pair used
/// by the components meets WCAG AA (4.5:1 for text, 3:1 for UI shapes);
/// `test/theme_contrast_test.dart` checks this so later tweaks can't regress.
abstract final class AppColors {
  // Brand anchors (light mode values), named for reference in docs/widget XML.
  static const forest = Color(0xFF1F4D3A);
  static const terracotta = Color(0xFF9A4F35);
  static const ivory = Color(0xFFFAF6EE);
  static const charcoal = Color(0xFF23221E);

  static const light = ColorScheme(
    brightness: Brightness.light,
    // Forest green: main actions, progress, links.
    primary: forest,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFCDE6D6),
    onPrimaryContainer: Color(0xFF0A2E1F),
    // Terracotta: sparing accent (warnings, highlights, the "left off" mark).
    secondary: terracotta,
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFF5DCD0),
    onSecondaryContainer: Color(0xFF3E1709),
    // Tertiary mirrors primary; the identity has two colours, not three.
    tertiary: Color(0xFF3F6355),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFD9E8E0),
    onTertiaryContainer: Color(0xFF13291F),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF9DEDC),
    onErrorContainer: Color(0xFF410E0B),
    // Ivory paper, stepping slightly darker for raised containers.
    surface: ivory,
    onSurface: charcoal,
    onSurfaceVariant: Color(0xFF58554D),
    surfaceContainerLowest: Color(0xFFFFFDF8),
    surfaceContainerLow: Color(0xFFF4EEE3),
    surfaceContainer: Color(0xFFEFE8DB),
    surfaceContainerHigh: Color(0xFFE9E1D3),
    surfaceContainerHighest: Color(0xFFE3DACB),
    surfaceDim: Color(0xFFDCD3C3),
    surfaceBright: ivory,
    outline: Color(0xFF857F73),
    outlineVariant: Color(0xFFD6CEBF),
    inverseSurface: Color(0xFF33312C),
    onInverseSurface: Color(0xFFF6F0E5),
    inversePrimary: Color(0xFF9DD0B4),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    // No M3 tint wash on elevated surfaces: keeps the paper colour honest.
    surfaceTint: Color(0x00000000),
  );

  static const dark = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF9DD0B4),
    onPrimary: Color(0xFF00382A),
    primaryContainer: Color(0xFF21503D),
    onPrimaryContainer: Color(0xFFC2EBD3),
    secondary: Color(0xFFEFB59C),
    onSecondary: Color(0xFF542210),
    secondaryContainer: Color(0xFF6E3420),
    onSecondaryContainer: Color(0xFFFFDBCC),
    tertiary: Color(0xFFA9CDBC),
    onTertiary: Color(0xFF12362A),
    tertiaryContainer: Color(0xFF2A4D40),
    onTertiaryContainer: Color(0xFFC5E9D8),
    error: Color(0xFFF2B8B5),
    onError: Color(0xFF601410),
    errorContainer: Color(0xFF8C1D18),
    onErrorContainer: Color(0xFFF9DEDC),
    // Warm near-black (reading in bed), not blue-grey.
    surface: Color(0xFF151412),
    onSurface: Color(0xFFECE6DA),
    onSurfaceVariant: Color(0xFFC9C2B4),
    surfaceContainerLowest: Color(0xFF0F0E0C),
    surfaceContainerLow: Color(0xFF1D1B18),
    surfaceContainer: Color(0xFF22201D),
    surfaceContainerHigh: Color(0xFF2C2A26),
    surfaceContainerHighest: Color(0xFF373430),
    surfaceDim: Color(0xFF151412),
    surfaceBright: Color(0xFF3B3934),
    outline: Color(0xFF938D80),
    outlineVariant: Color(0xFF46423B),
    inverseSurface: Color(0xFFECE6DA),
    onInverseSurface: Color(0xFF33312C),
    inversePrimary: forest,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    surfaceTint: Color(0x00000000),
  );
}
