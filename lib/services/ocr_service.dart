import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'page_number_detector.dart';

class OcrResult {
  /// Raw ML Kit text (shown in the debug panel).
  final String rawText;

  /// Lines with positions, input for PageNumberDetector.
  final List<OcrLine> lines;

  const OcrResult(this.rawText, this.lines);

  /// What we store as Session.pageText: whitespace tidied, length capped.
  /// The cap keeps the DB small and bounds what Day 2 sends to the recap
  /// Worker (~5 sessions × this).
  String get trimmedText {
    final tidy = lines
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((t) => t.isNotEmpty)
        .join('\n');
    return tidy.length <= maxStoredChars
        ? tidy
        : tidy.substring(0, maxStoredChars);
  }

  static const maxStoredChars = 3000; // roughly one dense book page
}

/// On-device text recognition (Google ML Kit, Latin script, offline).
class OcrService {
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  Future<OcrResult> read(String imagePath) async {
    // fromFilePath respects the photo's EXIF rotation, so portrait phone
    // photos are read upright.
    final result = await _recognizer.processImage(
      InputImage.fromFilePath(imagePath),
    );
    final lines = [
      for (final block in result.blocks)
        for (final line in block.lines)
          OcrLine(
            line.text,
            top: line.boundingBox.top,
            bottom: line.boundingBox.bottom,
            left: line.boundingBox.left,
            right: line.boundingBox.right,
          ),
    ];
    // ML Kit returns blocks roughly but not strictly top-to-bottom.
    lines.sort((a, b) => a.top.compareTo(b.top));
    return OcrResult(result.text, lines);
  }

  /// Releases the native ML Kit model. Call from the screen's dispose().
  Future<void> close() => _recognizer.close();
}
