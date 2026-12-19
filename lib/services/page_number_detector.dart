/// Finds the printed page number in OCR output.
///
/// Pure Dart (no Flutter / ML Kit types) so it can be unit-tested with fake
/// OCR lines: see test/page_number_detector_test.dart.
library;

/// One line of OCR text with its vertical position in the image (pixels,
/// y grows downward). Built from ML Kit's TextLine in ocr_service.dart.
/// One OCR word with its box (ML Kit "element"). Lets a line that OCR merged
/// across both pages of a spread be cut at the gutter (see PageColumns).
class OcrWord {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;
  const OcrWord(
    this.text, {
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  double get centerY => (top + bottom) / 2;
}

class OcrLine {
  final String text;
  final double top;
  final double bottom;
  // Horizontal position: used to split two-page spreads into columns
  // (PageColumns) and shown in the debug panel.
  final double left;
  final double right;

  /// Word boxes; may be empty (tests, or OCR without element boxes).
  final List<OcrWord> words;
  const OcrLine(
    this.text, {
    required this.top,
    required this.bottom,
    this.left = 0,
    this.right = 0,
    this.words = const [],
  });

  double get centerY => (top + bottom) / 2;
}

enum CandidatePosition { top, bottom }

/// A number that looks like it could be the page number.
class PageCandidate {
  final int value;
  final CandidatePosition position;
  final String lineText; // for the debug panel
  const PageCandidate(this.value, this.position, this.lineText);

  @override
  String toString() => '$value (${position.name}: "$lineText")';
}

class PageDetection {
  /// Best guess, or null if nothing plausible (UI leaves the field empty).
  final int? page;

  /// Every standalone number found near the top/bottom, plausible or not.
  final List<PageCandidate> candidates;

  const PageDetection(this.page, this.candidates);
}

class PageNumberDetector {
  PageNumberDetector._();

  /// Fraction of the text area's height counted as "top" or "bottom".
  static const edgeFraction = 0.12;

  /// How far ahead of the last saved page a reading session usually goes.
  static const typicalSessionPages = 80;

  /// Running heads can hold a number plus a short title ("142  THE HOBBIT").
  /// Longer lines are body text, where numbers are chapters, years, etc.
  static const _maxWordsInHeaderLine = 6;

  /// Rules (from SPEC.md):
  /// 1. Candidates = standalone integers (1–4 digits) near the top or bottom.
  /// 2. Plausible = 1..totalPages.
  /// 3. Prefer the candidate closest after lastPage within
  ///    (lastPage, lastPage + 80]. Otherwise the plausible candidate nearest
  ///    to lastPage (covers re-reading / jumping back).
  /// 4. None plausible → null.
  ///
  /// "Near the top/bottom" is measured against the *text area* (first to
  /// last OCR line), not the whole photo: phone photos often include the
  /// table or the facing page's edge, so the page itself rarely fills the
  /// frame. The first and last lines always count as edges.
  static PageDetection detect(
    List<OcrLine> lines, {
    required int lastPage,
    required int totalPages,
  }) {
    final candidates = findCandidates(lines);
    final plausible = candidates
        .where((c) => c.value >= 1 && c.value <= totalPages)
        .map((c) => c.value)
        .toSet()
        .toList();
    if (plausible.isEmpty) return PageDetection(null, candidates);

    final ahead =
        plausible
            .where((p) => p > lastPage && p <= lastPage + typicalSessionPages)
            .toList()
          ..sort();
    if (ahead.isNotEmpty) return PageDetection(ahead.first, candidates);

    plausible.sort(
      (a, b) => (a - lastPage).abs().compareTo((b - lastPage).abs()),
    );
    return PageDetection(plausible.first, candidates);
  }

  static List<PageCandidate> findCandidates(List<OcrLine> lines) {
    final textLines = lines.where((l) => l.text.trim().isNotEmpty).toList();
    if (textLines.isEmpty) return [];

    textLines.sort((a, b) => a.centerY.compareTo(b.centerY));
    final areaTop = textLines.map((l) => l.top).reduce((a, b) => a < b ? a : b);
    final areaBottom = textLines
        .map((l) => l.bottom)
        .reduce((a, b) => a > b ? a : b);
    final band = (areaBottom - areaTop) * edgeFraction;

    final result = <PageCandidate>[];
    for (var i = 0; i < textLines.length; i++) {
      final line = textLines[i];
      final CandidatePosition? pos;
      if (i == 0 || line.centerY <= areaTop + band) {
        pos = CandidatePosition.top;
      } else if (i == textLines.length - 1 ||
          line.centerY >= areaBottom - band) {
        pos = CandidatePosition.bottom;
      } else {
        continue; // body text: chapter numbers, years, etc. live here
      }
      final n = _standaloneNumber(line.text);
      if (n != null) result.add(PageCandidate(n, pos, line.text));
    }
    return result;
  }

  /// The page number in a line, if the line is just a number ("142",
  /// "- 142 -", "142.") or a short running head that starts or ends with
  /// one ("142 THE HOBBIT", "Chapter Three 57").
  static int? _standaloneNumber(String text) {
    // Strip decoration often printed around page numbers. A '|' touching
    // digits is kept: OCR often reads a serif "1" as '|'.
    final cleaned = text
        .replaceAll(RegExp(r'[—–\-·•.\[\]()]'), ' ')
        .replaceAll(RegExp(r'(?<![\dIlOo])\|(?![\dIlOo])'), ' ')
        .trim();
    final words = cleaned.split(RegExp(r'\s+'));
    if (words.length == 1) return _asNumber(words.single);
    if (words.length > _maxWordsInHeaderLine) return null;
    // Only the first or last word: a number in the middle of a heading
    // ("PART 2 THE RETURN") is not a page number.
    for (final w in [words.first, words.last]) {
      final n = _asNumber(w);
      if (n == null) continue;
      // A heading like "Chapter 12" puts the chapter number last; skip it.
      final prev = words[words.length - 2];
      if (w == words.last && _isSectionWord(prev)) continue;
      return n;
    }
    return null;
  }

  /// "142" → 142. Also fixes OCR look-alikes in serif fonts, seen on real
  /// photos: "II7" → 117, "l2" → 12, "1O3" → 103. Only when the token has
  /// at least one real digit, so words like "I" or "lo" never become numbers.
  static int? _asNumber(String word) {
    if (RegExp(r'^\d{1,4}$').hasMatch(word)) return int.parse(word);
    if (!RegExp(r'^[\dIl|Oo]{1,4}$').hasMatch(word)) return null;
    if (!RegExp(r'\d').hasMatch(word)) return null;
    final fixed = word
        .replaceAll(RegExp(r'[Il|]'), '1')
        .replaceAll(RegExp(r'[Oo]'), '0');
    return int.parse(fixed);
  }

  static bool _isSectionWord(String w) => const {
    'chapter',
    'part',
    'book',
    'section',
    'volume',
    'vol',
  }.contains(w.toLowerCase());
}
