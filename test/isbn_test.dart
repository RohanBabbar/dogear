import 'package:flutter_test/flutter_test.dart';
import 'package:pagesnap/services/isbn.dart';

void main() {
  test('valid ISBN-13 passes through', () {
    expect(Isbn.normalize('9780141439518'), '9780141439518');
  });

  test('hyphens and spaces are stripped', () {
    expect(Isbn.normalize('978-0-14-143951-8'), '9780141439518');
    expect(Isbn.normalize(' 978 0141439518 '), '9780141439518');
  });

  test('ISBN-10 is converted to ISBN-13', () {
    expect(Isbn.normalize('0141439513'), '9780141439518');
    expect(Isbn.normalize('080442957X'), '9780804429573');
  });

  test('bad checksum is rejected', () {
    expect(Isbn.normalize('9780141439519'), isNull);
    expect(Isbn.normalize('0141439514'), isNull);
  });

  test('non-book EAN-13 (e.g. groceries) is rejected', () {
    expect(Isbn.normalize('5000112548167'), isNull);
  });

  test('garbage is rejected', () {
    expect(Isbn.normalize(''), isNull);
    expect(Isbn.normalize('hello'), isNull);
  });
}
