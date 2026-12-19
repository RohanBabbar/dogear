import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/theme/tokens.dart';

/// The home-screen widget is native Android and can't read Dart tokens, so its
/// colours are copied into XML. This fails if the copies drift apart.
Map<String, Color> _readXml(String path) {
  final xml = File(path).readAsStringSync();
  return {
    for (final m in RegExp(
      r'<color name="(\w+)">#([0-9A-Fa-f]{6})</color>',
    ).allMatches(xml))
      m[1]!: Color(int.parse('FF${m[2]}', radix: 16)),
  };
}

void main() {
  const res = 'android/app/src/main/res';
  for (final (name, path, s) in [
    ('light', '$res/values/widget_colors.xml', AppColors.light),
    ('dark', '$res/values-night/widget_colors.xml', AppColors.dark),
  ]) {
    test('$name widget colours match the app tokens', () {
      final c = _readXml(path);
      expect(c['widget_bg'], s.surface);
      expect(c['widget_text'], s.onSurface);
      expect(c['widget_text_muted'], s.onSurfaceVariant);
      expect(c['widget_accent'], s.primary);
      expect(c['widget_track'], s.primaryContainer);
      expect(c['widget_cover_bg'], s.primaryContainer);
      expect(c['widget_cover_text'], s.onPrimaryContainer);
    });
  }
}
