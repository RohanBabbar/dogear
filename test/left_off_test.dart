import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagesnap/services/left_off.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  test('clean page: last sentence(s), page number dropped', () {
    expect(
      LeftOff.fromPageText(fixture('ocr_p23.txt')),
      'The woman who stepped onto the jetty carried a canvas bag and a '
      'letter, and she looked at him as though she had expected someone '
      'younger.',
    );
  });

  test('ALL-CAPS running header and page number skipped', () {
    final out = LeftOff.fromPageText(fixture('ocr_p24.txt'))!;
    expect(out, isNot(contains('KEEPER')));
    expect(out, endsWith('in the afternoon light.'));
  });

  test('real iPhone photo of a spread: fragments from the other page dropped', () {
    expect(
      LeftOff.fromPageText(fixture('ocr_p117.txt')),
      'He could not run such a risk of discovery again. It had been mad of '
      'him to have allowed the thing to emain, even for an hour, in a room to '
      'which any of his friends had access.',
    );
  });

  test('re-joins hyphenated line breaks', () {
    const text =
        'He sighed and touched the bell. The portrait must be hid-\n'
        'den away at all costs, and he knew it well enough by then.';
    expect(
      LeftOff.fromPageText(text),
      'He sighed and touched the bell. The portrait must be hidden away at '
      'all costs, and he knew it well enough by then.',
    );
  });

  test('page ending mid-sentence keeps the unfinished bit with …', () {
    const text =
        'She closed the door behind her and stood very still.\n'
        'Somewhere below, a dog began to bark at the passing\n';
    expect(
      LeftOff.fromPageText(text),
      'She closed the door behind her and stood very still. '
      'Somewhere below, a dog began to bark at the passing…',
    );
  });

  test('Mr. is not a sentence end', () {
    const text =
        'It was late when they arrived at the house of the old man.\n'
        'Mr. Hallward opened the door and looked at them both for a while.';
    expect(LeftOff.fromPageText(text), contains('Mr. Hallward opened'));
    expect(LeftOff.fromPageText(text), startsWith('It was late'));
  });

  test('nothing readable → null', () {
    expect(LeftOff.fromPageText(''), isNull);
    expect(LeftOff.fromPageText('117\n— 12 —\nII7'), isNull);
    expect(LeftOff.fromPageText('CHAPTER ONE\n3'), isNull);
  });

  test('very long sentence is cut from the front', () {
    final text = '${List.filled(80, 'word').join(' ')} end.';
    final out = LeftOff.fromPageText(text)!;
    expect(out.length, lessThanOrEqualTo(LeftOff.maxChars));
    expect(out, startsWith('…'));
    expect(out, endsWith('end.'));
  });

  group('reliability', () {
    test('garbled OCR → null (UI shows note or p. X)', () {
      expect(
        LeftOff.fromPageText(
          'Th3 rOom w s qlte dark whn sh3 cme in, aNd tHe lmp wvs l0w.',
        ),
        isNull,
      );
    });

    test('too short → null', () {
      expect(LeftOff.looksReliable('He sighed.'), isFalse);
    });

    test('ordinary prose with one OCR slip is fine', () {
      expect(
        LeftOff.looksReliable(
          'It had been mad of him to have allowed the thing to emain, even '
          'for an hour, in a room to which any of his friends had access.',
        ),
        isTrue,
      );
    });

    test("apostrophes, hyphens, I and a are words", () {
      expect(
        LeftOff.looksReliable(
          "I can't say it's a well-known fact, but she'd agree.",
        ),
        isTrue,
      );
    });
  });
}
