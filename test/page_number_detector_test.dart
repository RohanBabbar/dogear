import 'package:flutter_test/flutter_test.dart';
import 'package:pagesnap/services/page_number_detector.dart';

/// Fake OCR output for a phone photo of a book page (~3000 px tall).
/// Body lines sit between y=400 and y=2500; headers/footers outside that.
OcrLine line(String text, double top) =>
    OcrLine(text, top: top, bottom: top + 45);

List<OcrLine> body([List<String>? extra]) => [
  line('It was a bright cold day in April, and the clocks', 420),
  line('were striking thirteen. Winston Smith, his chin', 480),
  line('nuzzled into his breast in an effort to escape the', 540),
  line('vile wind, slipped quickly through the glass doors', 600),
  for (var i = 0; i < 25; i++)
    line('of Victory Mansions, though not quickly enough', 660.0 + i * 70),
  ...?extra?.map((t) => line(t, 1500)),
  line('to prevent a swirl of gritty dust from entering.', 2450),
];

void main() {
  group('PageNumberDetector.detect', () {
    test('number at the bottom (footer)', () {
      final lines = [...body(), line('142', 2620)];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 120,
        totalPages: 380,
      );
      expect(r.page, 142);
    });

    test('number at the top in a running head', () {
      final lines = [line('142    NINETEEN EIGHTY-FOUR', 300), ...body()];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 120,
        totalPages: 380,
      );
      expect(r.page, 142);
    });

    test('running head with number at the end', () {
      final lines = [line('The Ministry of Truth   57', 300), ...body()];
      final r = PageNumberDetector.detect(lines, lastPage: 40, totalPages: 380);
      expect(r.page, 57);
    });

    test('decorated footer "— 88 —"', () {
      final lines = [...body(), line('— 88 —', 2620)];
      final r = PageNumberDetector.detect(lines, lastPage: 60, totalPages: 380);
      expect(r.page, 88);
    });

    test('chapter numbers and years in the body are ignored', () {
      final lines = [
        line('CHAPTER 7', 300), // chapter heading at the top
        ...body([
          'In 1984 the Party had been in power for',
          'as he had written in chapter 3 of the book,',
          '12',
        ]),
        line('143', 2620),
      ];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 120,
        totalPages: 380,
      );
      expect(r.page, 143);
      expect(r.candidates.map((c) => c.value), isNot(contains(7)));
      expect(r.candidates.map((c) => c.value), isNot(contains(1984)));
      expect(r.candidates.map((c) => c.value), isNot(contains(12)));
    });

    test('year in footer larger than the book is not plausible', () {
      final lines = [...body(), line('1984', 2620)];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 120,
        totalPages: 380,
      );
      expect(r.page, isNull);
      expect(r.candidates.single.value, 1984); // still shown in debug panel
    });

    test('no number found', () {
      final r = PageNumberDetector.detect(
        body(),
        lastPage: 120,
        totalPages: 380,
      );
      expect(r.page, isNull);
      expect(r.candidates, isEmpty);
    });

    test('empty OCR output', () {
      final r = PageNumberDetector.detect([], lastPage: 0, totalPages: 380);
      expect(r.page, isNull);
    });

    test('page lower than last time is still returned', () {
      // Re-reading or went back: plausible, just not "ahead".
      final lines = [...body(), line('97', 2620)];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 150,
        totalPages: 380,
      );
      expect(r.page, 97);
    });

    test('prefers the candidate just after last page over a lower one', () {
      // Two-page spread: header shows 96 on the left page, 161 on the right.
      final lines = [line('96', 300), ...body(), line('161', 2620)];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 150,
        totalPages: 380,
      );
      expect(r.page, 161);
    });

    test('prefers the closest ahead when two pages are ahead', () {
      final lines = [line('152', 300), ...body(), line('153', 2620)];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 150,
        totalPages: 380,
      );
      expect(r.page, 152);
    });

    test('number beyond totalPages is rejected', () {
      final lines = [...body(), line('412', 2620)];
      final r = PageNumberDetector.detect(
        lines,
        lastPage: 300,
        totalPages: 380,
      );
      expect(r.page, isNull);
    });

    test('first snap of a new book (lastPage 0)', () {
      final lines = [...body(), line('9', 2620)];
      final r = PageNumberDetector.detect(lines, lastPage: 0, totalPages: 380);
      expect(r.page, 9);
    });
    test('real photo: serif "117" read by OCR as "II7"', () {
      final lines = [...body(), line('II7', 2620)];
      final r = PageNumberDetector.detect(lines, lastPage: 24, totalPages: 219);
      expect(r.page, 117);
    });

    test('other look-alikes: "l2", "1O3", "|42"', () {
      for (final (raw, want) in [('l2', 12), ('1O3', 103), ('|42', 142)]) {
        final lines = [...body(), line(raw, 2620)];
        final r = PageNumberDetector.detect(
          lines,
          lastPage: 0,
          totalPages: 300,
        );
        expect(r.page, want, reason: raw);
      }
    });

    test('look-alike letters without a digit are not numbers', () {
      // "I" (pronoun), "Io", "II" on their own at the bottom: not pages.
      for (final raw in ['I', 'Io', 'II', 'lol']) {
        final lines = [...body(), line(raw, 2620)];
        final r = PageNumberDetector.detect(
          lines,
          lastPage: 0,
          totalPages: 300,
        );
        expect(r.page, isNull, reason: raw);
      }
    });

    test('decorated footer with bars "| 57 |"', () {
      final lines = [...body(), line('| 57 |', 2620)];
      final r = PageNumberDetector.detect(lines, lastPage: 40, totalPages: 300);
      expect(r.page, 57);
    });
  });
}
