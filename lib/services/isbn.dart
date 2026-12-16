/// ISBN helpers. Pure functions (no Flutter), unit-tested in test/isbn_test.dart.
///
/// Book barcodes are EAN-13 codes starting with 978 or 979 (= ISBN-13).
/// We always store ISBN-13 so the duplicate check works no matter how the
/// ISBN was entered (barcode, or typed as ISBN-10).
class Isbn {
  Isbn._();

  /// Returns a valid ISBN-13 (digits only), or null if [raw] isn't an ISBN.
  /// Accepts ISBN-13 or ISBN-10, with or without hyphens/spaces.
  static String? normalize(String raw) {
    final s = raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (RegExp(r'^97[89]\d{10}$').hasMatch(s)) {
      return _isValid13(s) ? s : null;
    }
    if (RegExp(r'^\d{9}[\dX]$').hasMatch(s)) {
      return _isValid10(s) ? _convert10to13(s) : null;
    }
    return null;
  }

  // ISBN-13 checksum: weights alternate 1,3,1,3... total must be % 10 == 0.
  static bool _isValid13(String s) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(s[i]) * (i.isEven ? 1 : 3);
    }
    return sum % 10 == 0;
  }

  // ISBN-10 checksum: weights 10..1, 'X' = 10, total must be % 11 == 0.
  static bool _isValid10(String s) {
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      final v = s[i] == 'X' ? 10 : int.parse(s[i]);
      sum += v * (10 - i);
    }
    return sum % 11 == 0;
  }

  static String _convert10to13(String s) {
    final core = '978${s.substring(0, 9)}';
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += int.parse(core[i]) * (i.isEven ? 1 : 3);
    }
    final check = (10 - sum % 10) % 10;
    return '$core$check';
  }
}
