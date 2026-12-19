import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagesnap/services/left_off.dart';
import 'package:pagesnap/services/ocr_service.dart';
import 'package:pagesnap/services/page_columns.dart';
import 'package:pagesnap/services/page_number_detector.dart';

/// A fake OCR line: words laid out from [x] with fixed widths, on row [y].
/// [shift] moves a word right by `shift · y` (a tilted gutter).
OcrLine line(String text, double x, double y, {double shift = 0}) {
  final words = <OcrWord>[];
  var left = x + shift * y;
  for (final w in text.split(' ')) {
    final width = 14.0 * w.length;
    words.add(
      OcrWord(w, left: left, top: y, right: left + width, bottom: y + 20),
    );
    left += width + 10;
  }
  return OcrLine(
    text,
    top: y,
    bottom: y + 20,
    left: words.first.left,
    right: words.last.right,
    words: words,
  );
}

/// ML Kit's habit on spreads: one "line" made of a left-page line and the
/// right-page line at the same height.
OcrLine merged(OcrLine a, OcrLine b) => OcrLine(
  '${a.text} ${b.text}',
  top: a.top,
  bottom: a.bottom,
  left: a.left,
  right: b.right,
  words: [...a.words, ...b.words],
);

const leftPage = [
  'The lamp was low and the room was quiet',
  'when she finally put the letter down and',
  'looked out at the rain on the dark street.',
  'Nobody had told her the house was sold.',
];
const rightPage = [
  'Across town the train pulled in at last',
  'and the porter carried two heavy cases',
  'towards the waiting cab by the station.',
  'He paid him and did not look back once.',
];

/// Left page from x=100, right page from x=1000, each line at the same
/// height on both pages; the bottom two rows come merged, as on the real
/// photo. Page numbers 66 (left) and 67 (right) at the bottom.
List<OcrLine> spread({double shift = 0, bool numbers = true}) {
  final lines = <OcrLine>[];
  for (var i = 0; i < leftPage.length; i++) {
    final y = 100.0 + 60 * i;
    final l = line(leftPage[i], 100, y, shift: shift);
    final r = line(rightPage[i], 1000, y, shift: shift);
    if (i >= 2) {
      lines.add(merged(l, r));
    } else {
      lines
        ..add(l)
        ..add(r);
    }
  }
  if (numbers) {
    lines
      ..add(line('66', 450, 500, shift: shift))
      ..add(line('67', 1350, 500, shift: shift));
  }
  return lines..sort((a, b) => a.top.compareTo(b.top));
}

String textOf(PageText t) => OcrResult.tidyText(t.lines);

void main() {
  group('two-page spread', () {
    test('keeps the page with the saved page number, top to bottom', () {
      final picked = PageColumns.select(spread(), page: 66);
      expect(picked.source, PageTextSource.column);
      expect(picked.column, 'left');
      expect(textOf(picked), [...leftPage, '66'].join('\n'));
    });

    test('the other page when the right one was saved', () {
      final picked = PageColumns.select(spread(), page: 67);
      expect(picked.column, 'right');
      expect(textOf(picked), [...rightPage, '67'].join('\n'));
    });

    test('a merged line is cut at the gutter', () {
      final (left, right) = PageColumns.split(
        spread(),
        PageColumns.findGutter(spread())!,
      );
      expect(left.map((l) => l.text), contains(leftPage[3]));
      expect(right.map((l) => l.text), contains(rightPage[3]));
    });

    test('a tilted gutter (curved page, slanted photo) is still found', () {
      final picked = PageColumns.select(spread(shift: 0.3), page: 66);
      expect(picked.column, 'left');
      expect(textOf(picked), [...leftPage, '66'].join('\n'));
    });

    test('where you left off reads only the saved page', () {
      final text = OcrResult('', spread()).pageTextFor(66);
      expect(
        LeftOff.fromPageText(text),
        'The lamp was low and the room was quiet when she finally put the '
        'letter down and looked out at the rain on the dark street. '
        'Nobody had told her the house was sold.',
      );
      // The old behaviour mixed both pages.
      expect(
        LeftOff.fromPageText(OcrResult('', spread()).trimmedText),
        contains('He paid him'),
      );
    });

    test('no page number and pages alike: unreliable, nothing stored', () {
      final picked = PageColumns.select(spread(numbers: false), page: 66);
      expect(picked.source, PageTextSource.unreliable);
      expect(OcrResult('', spread(numbers: false)).pageTextFor(66), '');
      expect(LeftOff.fromPageText(''), isNull);
    });

    test(
      'a narrow strip of the facing page is dropped even without a number',
      () {
        final lines = <OcrLine>[
          for (var i = 0; i < 6; i++) ...[
            line(
              'ad just',
              0,
              100.0 + 60 * i,
            ), // cut-off edge of the other page
            line(
              '${leftPage[i % 4]} and then some more words',
              600,
              100.0 + 60 * i,
            ),
          ],
        ];
        final picked = PageColumns.select(lines, page: 117);
        expect(picked.column, 'right');
        expect(textOf(picked), isNot(contains('ad just')));
      },
    );

    test('lines without word boxes count as one word each', () {
      final lines = [
        for (final l in spread())
          OcrLine(
            l.text,
            top: l.top,
            bottom: l.bottom,
            left: l.left,
            right: l.right,
          ),
      ];
      // Merged lines can't be cut without words, but the gutter search
      // still runs and nothing crashes.
      expect(() => PageColumns.select(lines, page: 66), returnsNormally);
    });
  });

  group('single page', () {
    test('all lines kept', () {
      final lines = [
        for (var i = 0; i < 8; i++) line(leftPage[i % 4], 100, 100.0 + 60 * i),
        line('66', 450, 600),
      ];
      final picked = PageColumns.select(lines, page: 66);
      expect(picked.source, PageTextSource.singlePage);
      expect(picked.lines, lines);
    });

    test('a narrow gap between words on one page is not a gutter', () {
      // Every row has a word gap at the same x (a "river"): ~1 space wide.
      final lines = [
        for (var i = 0; i < 10; i++)
          line('aaaaaa bbbbbbb cccccccc dddd eeeeee', 100, 100.0 + 40 * i),
        line('66', 300, 520),
      ];
      expect(PageColumns.findGutter(lines), isNull);
      expect(
        PageColumns.select(lines, page: 66).source,
        PageTextSource.singlePage,
      );
    });

    test('too little text: no spread', () {
      expect(PageColumns.findGutter([line('a few words only', 0, 0)]), isNull);
    });
  });

  group('page number detector still sees the column', () {
    test('66 found in the left column', () {
      final (left, _) = PageColumns.split(
        spread(),
        PageColumns.findGutter(spread())!,
      );
      expect(
        PageNumberDetector.findCandidates(left).map((c) => c.value),
        contains(66),
      );
    });
  });

  // Real iPhone photos of two-page spreads (OCR lines + word boxes captured
  // on the emulator by integration_test/real_photos_test.dart).
  group('real photos', () {
    List<OcrLine> load(String name) {
      double d(Object? n) => (n as num).toDouble();
      final lines = [
        for (final raw in File('test/fixtures/$name').readAsLinesSync())
          if (raw.trim().isNotEmpty)
            () {
              final j = jsonDecode(raw) as Map<String, dynamic>;
              final b = j['b'] as List;
              return OcrLine(
                j['t'] as String,
                left: d(b[0]),
                top: d(b[1]),
                right: d(b[2]),
                bottom: d(b[3]),
                words: [
                  for (final w in j['w'] as List)
                    OcrWord(
                      w['t'] as String,
                      left: d(w['b'][0]),
                      top: d(w['b'][1]),
                      right: d(w['b'][2]),
                      bottom: d(w['b'][3]),
                    ),
                ],
              );
            }(),
      ];
      return lines..sort((a, b) => a.top.compareTo(b.top));
    }

    test('p.66 (spread, hand on the page): left page only', () {
      final lines = load('ocr_spread_p66.jsonl');
      final picked = PageColumns.select(lines, page: 66);
      expect(picked.column, 'left');
      final before = LeftOff.withoutReliabilityCheck(
        OcrResult('', lines).trimmedText,
      )!;
      final after = LeftOff.fromPageText(OcrResult('', lines).pageTextFor(66))!;
      // Before: right-page lines mixed in ("appreciated her playing").
      expect(before, contains('appreciated her playing'));
      expect(after, isNot(contains('appreciated her playing')));
      expect(after, isNot(contains('wanted to let her out')));
      expect(after, contains('reason to keep himself hidden'));
      expect(after, endsWith('hairs, and remains of…'));
    });

    test('p.117 (spread, facing page cut off): right page only', () {
      final lines = load('ocr_spread_p117.jsonl');
      final picked = PageColumns.select(lines, page: 117);
      expect(picked.column, 'right');
      expect(
        LeftOff.fromPageText(OcrResult('', lines).pageTextFor(117)),
        'He could not run such a risk of discovery again. It had been mad of '
        'him to have allowed the thing to remain, even for an hour, in a room '
        'to which any of his friends had access.',
      );
    });
  });
}
