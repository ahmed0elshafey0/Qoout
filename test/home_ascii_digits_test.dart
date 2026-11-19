import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/home_ascii_digits.dart';

void main() {
  test('normalizes Arabic-Indic numerals to western numerals', () {
    expect(homeAsciiDigits('٠ من ٣٠ · متبقي ٢٩ دقيقة'),
        '0 من 30 · متبقي 29 دقيقة');
  });

  test('normalizes Eastern Arabic numerals and leaves words unchanged', () {
    expect(homeAsciiDigits('العصر ۰۲:۳۸ م، 7 جمادى الآخرة ۱۴۴۸ هـ'),
        'العصر 02:38 م، 7 جمادى الآخرة 1448 هـ');
  });

  test('preserves existing Latin digits and punctuation', () {
    expect(homeAsciiDigits('2026/11/17 02:38'), '2026/11/17 02:38');
  });
}
