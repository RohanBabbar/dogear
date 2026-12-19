import 'package:flutter/foundation.dart';

/// "Where you left off": the last 1–2 sentences of the OCR text from the
/// most recent snap, cleaned up. Pure Dart, on-device, no network.
///
/// OCR text arrives one printed line per `\n`. On a real photo it also
/// contains running headers, the page number and, when the photo shows a
/// two-page spread, half-lines cut off at the edge of the other page. Real
/// body lines are all roughly the same length, so "much shorter than a
/// typical line" is a strong signal for junk.
class LeftOff {
  /// Upper bound for the snippet (widget shows ~3 lines).
  static const maxChars = 260;

  /// A line shorter than this fraction of a typical body line is junk
  /// (unless it's the short last line of a paragraph, see below).
  static const _shortLineFraction = 0.6;

  /// Returns null if nothing readable is left after cleaning.
  ///
  /// Also null if what's left looks unreliable: the UI then shows the note
  /// or "p. X" instead (better nothing than garbled text).
  static String? fromPageText(String pageText) {
    final body = _bodyText(pageText);
    if (body == null) return null;
    final snippet = _lastSentences(body);
    return looksReliable(snippet) ? snippet : null;
  }

  /// The old behaviour (no reliability check), for before/after comparisons.
  @visibleForTesting
  static String? withoutReliabilityCheck(String pageText) {
    final body = _bodyText(pageText);
    return body == null ? null : _lastSentences(body);
  }

  /// Fewer words than this isn't worth showing as "where you left off".
  static const minWords = 6;

  /// Share of broken-looking words above which OCR is considered garbled.
  static const maxBrokenShare = 0.2;

  static final _edgePunct = RegExp(r'^[^A-Za-z0-9À-ÿ]+|[^A-Za-z0-9À-ÿ]+$');

  /// Heuristic for OCR garbage: words like "rOom", "Th3", "w", "æ".
  static bool looksReliable(String snippet) {
    final words = snippet
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(_edgePunct, ''))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length < minWords) return false;
    final broken = words.where(_looksBroken).length;
    return broken / words.length <= maxBrokenShare;
  }

  static bool _looksBroken(String w) {
    // Letters (incl. accented), apostrophes and inner hyphens only.
    if (!RegExp(r"^[A-Za-zÀ-ÿ]+(['’-][A-Za-zÀ-ÿ]+)*$").hasMatch(w)) {
      return true; // digits mixed in, stray symbols
    }
    if (w.length == 1) return !const {'a', 'A', 'I', 'O'}.contains(w);
    if (!RegExp('[aeiouyAEIOUYÀ-ÿ]').hasMatch(w)) return true; // "wvhr"
    // lower→UPPER inside a word ("oWn", "rOom"); "McCoy"-style is rare.
    return RegExp('[a-z][A-Z]').hasMatch(w);
  }

  /// Keeps only lines that look like running prose, joined into one string
  /// (hyphenated line breaks re-joined).
  static String? _bodyText(String pageText) {
    final lines = pageText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final prose = lines.where(_looksLikeProse).toList();
    if (prose.isEmpty) return null;

    // "Typical" = 75th percentile length of prose-ish lines; robust to a few
    // long or short ones.
    final lengths = prose.map((l) => l.length).toList()..sort();
    final typical =
        lengths[(lengths.length * 0.75).floor().clamp(0, lengths.length - 1)];
    final minLen = typical * _shortLineFraction;

    final kept = <String>[];
    for (final line in prose) {
      final long = line.length >= minLen;
      // Last line of a paragraph is short but legit: it continues a kept line
      // that hadn't finished its sentence, and it ends one.
      final paragraphEnd =
          kept.isNotEmpty &&
          !_endsSentence(kept.last) &&
          _endsSentence(line) &&
          // one word is OK if it clearly continues ("younger.")
          (line.split(' ').length >= 2 || RegExp(r'^[a-z]').hasMatch(line));
      if (long || paragraphEnd) kept.add(line);
    }
    if (kept.isEmpty) return null;

    final buf = StringBuffer(kept.first);
    for (final line in kept.skip(1)) {
      final prev = buf.toString();
      // "hid-" + "den away" → "hidden away" (only when the next line starts
      // lowercase, so real dashes stay).
      if (prev.endsWith('-') && RegExp(r'^[a-z]').hasMatch(line)) {
        buf
          ..clear()
          ..write(prev.substring(0, prev.length - 1))
          ..write(line);
      } else {
        buf.write(' $line');
      }
    }
    final text = buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length < 30 ? null : text;
  }

  /// Drops page numbers, ALL-CAPS headers and symbol junk.
  static bool _looksLikeProse(String line) {
    final letters = RegExp(r'[A-Za-z]').allMatches(line).length;
    if (letters < 3) return false; // "24", "II7", "—"
    if (letters / line.length < 0.6) return false; // mostly symbols/digits
    final upper = RegExp(r'[A-Z]').allMatches(line).length;
    if (letters >= 6 && upper / letters > 0.7) return false; // running header
    return true;
  }

  static bool _endsSentence(String s) =>
      RegExp(r'''[.!?]['"’”)]*$''').hasMatch(s.trim());

  // Don't treat "Mr." etc. as the end of a sentence.
  static final _abbrev = RegExp(r'\b(Mr|Mrs|Ms|Dr|St|Mt|Jr|Sr|Prof|vs)\.$');

  /// Last complete sentence(s), or the last sentence plus the unfinished one
  /// the page stops in ("…"), within [maxChars].
  static String _lastSentences(String text) {
    final pieces = <String>[];
    var start = 0;
    final end = RegExp(r'''[.!?]['"’”)]*(?=\s|$)''');
    for (final m in end.allMatches(text)) {
      final candidate = text.substring(start, m.end).trim();
      if (_abbrev.hasMatch(candidate)) continue;
      if (candidate.isNotEmpty) pieces.add(candidate);
      start = m.end;
    }
    final tail = text.substring(start).trim();
    // The page ends mid-sentence: that half-sentence IS where they stopped.
    if (tail.split(' ').length >= 3) pieces.add('$tail…');
    if (pieces.isEmpty) return _trimFront(text);

    final picked = <String>[pieces.last];
    if (pieces.length >= 2) {
      final withPrev = '${pieces[pieces.length - 2]} ${pieces.last}';
      if (withPrev.length <= maxChars) {
        picked.insert(0, pieces[pieces.length - 2]);
      }
    }
    return _trimFront(picked.join(' '));
  }

  /// If still too long, keep the END (closest to where they stopped).
  static String _trimFront(String s) {
    if (s.length <= maxChars) return s;
    final cut = s.substring(s.length - maxChars + 1);
    final space = cut.indexOf(' ');
    return '…${space >= 0 ? cut.substring(space + 1) : cut}';
  }
}
