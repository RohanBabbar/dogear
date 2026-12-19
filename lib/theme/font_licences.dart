import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bundled font families and their licence files (SIL Open Font License).
/// The OFL requires the licence to travel with the font, so it's shown in
/// the app's licence page (`showLicensePage`) next to the package licences.
const fontLicences = {
  'Literata': 'assets/fonts/OFL-Literata.txt',
  'Inter': 'assets/fonts/OFL-Inter.txt',
};

/// Call once at startup. Lazy: the files are only read if the licence page
/// is opened.
void registerFontLicences() {
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: family, value: asset) in fontLicences.entries) {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString(asset));
    }
  });
}
