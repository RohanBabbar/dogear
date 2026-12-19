/// Two-page spreads: keep only the page the user is reading.
///
/// A photo of an open book often shows both pages, and OCR then reads lines
/// straight across them (ML Kit even merges a line of the left page with one
/// of the right page into a single line). Here the word boxes are split into
/// two columns at the gutter, and only the column that holds the page number
/// is kept, read top to bottom.
///
/// Pure Dart (no Flutter / ML Kit types): see test/page_columns_test.dart.
library;

import 'page_number_detector.dart';

/// How the stored page text was chosen.
enum PageTextSource {
  /// One page in the photo: every line.
  singlePage,

  /// A two-page spread: only the column with the page number.
  column,

  /// A spread where the right column couldn't be told apart: nothing is
  /// stored, so "where you left off" shows the note or the page instead of
  /// mixed text.
  unreliable,
}

class PageText {
  final List<OcrLine> lines;
  final PageTextSource source;

  /// For the debug panel: "left" / "right" when a column was picked.
  final String? column;
  const PageText(this.lines, this.source, {this.column});
}

/// A gutter: the line x = a + b·(y − midY) that separates the two pages.
class Gutter {
  final double a;
  final double b;
  final double midY;
  const Gutter(this.a, this.b, this.midY);

  double xAt(double y) => a + b * (y - midY);
}

class PageColumns {
  PageColumns._();

  /// Fewer words than this: not enough text to find a gutter.
  static const _minWords = 20;

  /// Each side of a spread needs at least this many words…
  static const _minWordsPerSide = 5;

  /// …on at least this many different lines.
  static const _minRowsPerSide = 3;

  /// The gutter may tilt (curved pages, a photo taken at an angle): slopes
  /// up to ±0.2 px across per px down are tried.
  static const _maxSlope = 0.2;
  static const _slopeStep = 0.01;

  /// Horizontal positions tried for the gutter, across the text's width.
  static const _positions = 300;

  /// The gutter is looked for between 8% and 92% of the text's width (a
  /// cut-off strip of the facing page can be narrow).
  static const _edge = 0.08;

  /// Minimum gutter width, in line heights. Gaps between words on one page
  /// ("rivers") are about half a line height; on real photos of a spread the
  /// widest straight corridor is only ~1 line height, because the pages curve
  /// towards the spine (measured: p.66 1.01, p.117 1.13). 0.6 sits between.
  static const _minGutterLineHeights = 0.6;

  /// The other column counts as fragments (and is dropped even without a
  /// page number) when the chosen one has this many times more words.
  static const _dominant = 3.0;

  /// The lines to keep as the page's text, for the page the user saved
  /// ([page] = the page number in the form).
  static PageText select(List<OcrLine> lines, {int? page}) {
    final gutter = findGutter(lines);
    if (gutter == null) return PageText(lines, PageTextSource.singlePage);
    final (left, right) = split(lines, gutter);

    bool hasPage(List<OcrLine> column) =>
        page != null &&
        PageNumberDetector.findCandidates(column).any((c) => c.value == page);
    final inLeft = hasPage(left);
    final inRight = hasPage(right);
    if (inLeft != inRight) {
      return inLeft
          ? PageText(left, PageTextSource.column, column: 'left')
          : PageText(right, PageTextSource.column, column: 'right');
    }
    // No page number (or both): fall back on size, when one side is clearly
    // the page and the other the cut-off edge of the facing one.
    final l = _wordCount(left), r = _wordCount(right);
    if (l >= r * _dominant) {
      return PageText(left, PageTextSource.column, column: 'left');
    }
    if (r >= l * _dominant) {
      return PageText(right, PageTextSource.column, column: 'right');
    }
    return const PageText([], PageTextSource.unreliable);
  }

  /// The gutter of a two-page spread, or null for a single page: the widest
  /// slanted corridor that no word box crosses, with enough text on both
  /// sides.
  static Gutter? findGutter(List<OcrLine> lines) {
    final words = [for (final l in lines) ..._wordsOf(l)];
    if (words.length < _minWords) return null;
    final minX = words.map((w) => w.left).reduce((a, b) => a < b ? a : b);
    final maxX = words.map((w) => w.right).reduce((a, b) => a > b ? a : b);
    final minY = words.map((w) => w.top).reduce((a, b) => a < b ? a : b);
    final maxY = words.map((w) => w.bottom).reduce((a, b) => a > b ? a : b);
    final width = maxX - minX;
    if (width <= 0) return null;
    final midY = (minY + maxY) / 2;
    final step = width * (1 - 2 * _edge) / _positions;

    Gutter? best;
    var bestRun = 0;
    final slopes = (2 * _maxSlope / _slopeStep).round();
    for (var s = 0; s <= slopes; s++) {
      final b = -_maxSlope + s * _slopeStep;
      var run = 0;
      for (var i = 0; i <= _positions; i++) {
        final a = minX + width * _edge + i * step;
        final crossed = words.any((w) {
          final x = a + b * (w.centerY - midY);
          return w.left < x && x < w.right;
        });
        if (!crossed) {
          run++;
          if (run > bestRun) {
            // the middle of this empty corridor so far
            final g = Gutter(a - (run - 1) * step / 2, b, midY);
            if (_bothSidesHaveText(words, g)) {
              bestRun = run;
              best = g;
            }
          }
        } else {
          run = 0;
        }
      }
    }
    if (best == null) return null;
    final heights = words.map((w) => w.bottom - w.top).toList()..sort();
    final lineHeight = heights[heights.length ~/ 2];
    if (bestRun * step < lineHeight * _minGutterLineHeights) return null;
    return best;
  }

  /// The lines' words on each side of [gutter], as (left, right) columns
  /// read top to bottom. A line OCR merged across both pages is cut in two.
  static (List<OcrLine>, List<OcrLine>) split(
    List<OcrLine> lines,
    Gutter gutter,
  ) {
    final left = <OcrLine>[], right = <OcrLine>[];
    for (final line in lines) {
      final words = _wordsOf(line);
      bool isLeft(OcrWord w) => (w.left + w.right) / 2 < gutter.xAt(w.centerY);
      final l = words.where(isLeft).toList();
      final r = words.where((w) => !isLeft(w)).toList();
      if (r.isEmpty) {
        left.add(line);
      } else if (l.isEmpty) {
        right.add(line);
      } else {
        left.add(_lineOf(l));
        right.add(_lineOf(r));
      }
    }
    int byTop(OcrLine a, OcrLine b) => a.top.compareTo(b.top);
    return (left..sort(byTop), right..sort(byTop));
  }

  static bool _bothSidesHaveText(List<OcrWord> words, Gutter g) {
    final leftRows = <int>{}, rightRows = <int>{};
    var l = 0, r = 0;
    for (final w in words) {
      final row = w.centerY ~/ 1; // distinct line positions
      if ((w.left + w.right) / 2 < g.xAt(w.centerY)) {
        l++;
        leftRows.add(row);
      } else {
        r++;
        rightRows.add(row);
      }
    }
    return l >= _minWordsPerSide &&
        r >= _minWordsPerSide &&
        leftRows.length >= _minRowsPerSide &&
        rightRows.length >= _minRowsPerSide;
  }

  /// A line's words; a line without word boxes counts as one word.
  static List<OcrWord> _wordsOf(OcrLine l) => l.words.isNotEmpty
      ? l.words
      : [
          OcrWord(
            l.text,
            left: l.left,
            top: l.top,
            right: l.right,
            bottom: l.bottom,
          ),
        ];

  static OcrLine _lineOf(List<OcrWord> words) {
    words.sort((a, b) => a.left.compareTo(b.left));
    double min(double a, double b) => a < b ? a : b;
    double max(double a, double b) => a > b ? a : b;
    return OcrLine(
      words.map((w) => w.text).join(' '),
      top: words.map((w) => w.top).reduce(min),
      bottom: words.map((w) => w.bottom).reduce(max),
      left: words.first.left,
      right: words.map((w) => w.right).reduce(max),
      words: words,
    );
  }

  static int _wordCount(List<OcrLine> lines) =>
      lines.fold(0, (n, l) => n + _wordsOf(l).length);
}
