import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/theme/tokens.dart';

/// WCAG 2.x contrast ratio (1..21) between two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  const text = 4.5; // WCAG AA, normal text
  const ui = 3.0; // WCAG AA, icons / field borders / progress fill

  for (final (name, s) in [
    ('light', AppColors.light),
    ('dark', AppColors.dark),
  ]) {
    group('$name scheme', () {
      final pairs = <(String, Color, Color, double)>[
        ('text on page', s.onSurface, s.surface, text),
        ('text on card', s.onSurface, s.surfaceContainerLow, text),
        ('text on highest container', s.onSurface, s.surfaceContainerHighest, text),
        ('muted text on page', s.onSurfaceVariant, s.surface, text),
        ('muted text on card', s.onSurfaceVariant, s.surfaceContainerLow, text),
        ('muted text on field', s.onSurfaceVariant, s.surfaceContainerLowest, text),
        ('primary text/link on page', s.primary, s.surface, text),
        ('primary text on card', s.primary, s.surfaceContainerLow, text),
        ('filled button label', s.onPrimary, s.primary, text),
        ('info banner text', s.onPrimaryContainer, s.primaryContainer, text),
        ('info banner icon', s.primary, s.primaryContainer, ui),
        ('accent text on page', s.secondary, s.surface, text),
        ('accent button label', s.onSecondary, s.secondary, text),
        ('warning banner text', s.onSecondaryContainer, s.secondaryContainer, text),
        ('warning banner icon', s.secondary, s.secondaryContainer, ui),
        ('error text on page', s.error, s.surface, text),
        ('error banner text', s.onErrorContainer, s.errorContainer, text),
        ('snackbar text', s.onInverseSurface, s.inverseSurface, text),
        ('field / outlined button border', s.outline, s.surface, ui),
        ('progress fill vs track', s.primary, s.primaryContainer, ui),
      ];
      for (final (label, fg, bg, min) in pairs) {
        test('$label ≥ $min:1', () {
          expect(contrast(fg, bg), greaterThanOrEqualTo(min));
        });
      }
    });
  }
}
