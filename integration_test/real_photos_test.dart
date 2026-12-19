// "Where you left off" on real photos, on a device or emulator (ML Kit runs
// only there). The photos are never in the repo: copy them into the app's
// private folder first, e.g. for p.66:
//
//   adb push p66.jpg /data/local/tmp/p66.jpg
//   adb shell run-as com.rohanbabbar.pagesnap mkdir -p files/probe
//   adb shell run-as com.rohanbabbar.pagesnap cp /data/local/tmp/p66.jpg files/probe/p66.jpg
//   flutter test integration_test/real_photos_test.dart -d <device>
//
// Each file is named p<page>.jpg; missing ones are skipped. Prints the
// snippet before (every OCR line) and after (only the saved page's column),
// and prints each OCR line + word boxes as `OCRJSON p<page> {...}`: those
// become fixtures for the host unit tests (test/fixtures/). Note: the run
// uninstalls the app afterwards, which deletes the app's data.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pagesnap/services/left_off.dart';
import 'package:pagesnap/services/ocr_service.dart';
import 'package:pagesnap/services/page_columns.dart';
import 'package:pagesnap/services/page_number_detector.dart';

const folder = '/data/user/0/com.rohanbabbar.pagesnap/files/probe';

Map<String, Object?> _lineJson(OcrLine l) => {
  't': l.text,
  'b': [l.left, l.top, l.right, l.bottom],
  'w': [
    for (final w in l.words)
      {
        't': w.text,
        'b': [w.left, w.top, w.right, w.bottom],
      },
  ],
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final photos = Directory(folder).existsSync()
      ? (Directory(folder).listSync().whereType<File>().where(
          (f) => RegExp(r'/p\d+\.jpg$').hasMatch(f.path),
        )).toList()
      : <File>[];

  test('real photos: before / after', () async {
    if (photos.isEmpty) {
      markTestSkipped('no photos in $folder');
      return;
    }
    final ocr = OcrService();
    for (final photo in photos..sort((a, b) => a.path.compareTo(b.path))) {
      final page = int.parse(
        RegExp(r'p(\d+)\.jpg$').firstMatch(photo.path)!.group(1)!,
      );
      final result = await ocr.read(photo.path);
      // One OCR line per output line, so the host can capture them as a
      // fixture (the app, and its files, are uninstalled after the run).
      for (final l in result.lines) {
        // ignore: avoid_print
        print('OCRJSON p$page ${jsonEncode(_lineJson(l))}');
      }
      final picked = PageColumns.select(result.lines, page: page);
      // ignore: avoid_print
      print(
        'p.$page  ${picked.source.name} ${picked.column ?? ''}\n'
        '  BEFORE: ${LeftOff.withoutReliabilityCheck(result.trimmedText) ?? '(not shown)'}\n'
        '  AFTER:  ${LeftOff.fromPageText(result.pageTextFor(page)) ?? '(not shown: note or p. $page)'}',
      );
    }
    await ocr.close();
  });
}
