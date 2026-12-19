import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagesnap/theme/font_licences.dart';
import 'package:pagesnap/theme/typography.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'both font families are bundled with every weight the theme uses',
    () async {
      final manifest = (json.decode(
        await rootBundle.loadString('FontManifest.json'),
      ) as List).cast<Map<String, dynamic>>();
      Map<String, dynamic> family(String name) =>
          manifest.firstWhere((f) => f['family'] == name);

      final serif = (family(AppFonts.serif)['fonts'] as List).cast<Map>();
      final sans = (family(AppFonts.sans)['fonts'] as List).cast<Map>();
      // Regular (no weight key = 400), italic, 500, 600.
      expect(
        serif.map((f) => '${f['weight'] ?? 400}${f['style'] ?? ''}'),
        containsAll(['400', '400italic', '500', '600']),
      );
      expect(
        sans.map((f) => '${f['weight'] ?? 400}'),
        containsAll(['400', '500', '600']),
      );
      // Every listed file is really in the bundle.
      for (final f in [...serif, ...sans]) {
        final data = await rootBundle.load(f['asset'] as String);
        expect(data.lengthInBytes, greaterThan(50000), reason: '${f['asset']}');
      }
    },
  );

  test('font licences are registered and readable', () async {
    registerFontLicences();
    final entries = await LicenseRegistry.licenses.toList();
    for (final family in [AppFonts.serif, AppFonts.sans]) {
      final entry = entries.firstWhere((e) => e.packages.contains(family));
      final text = entry.paragraphs.map((p) => p.text).join('\n');
      expect(text, contains('SIL OPEN FONT LICENSE'), reason: family);
    }
    expect(fontLicences.keys, [AppFonts.serif, AppFonts.sans]);
  });
}
