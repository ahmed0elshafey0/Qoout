import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/hizb_markers.dart';
import 'package:qoout/quran/reader_typography.dart';

void main() {
  test('all 60 hizbs include four distinct rub boundaries', () {
    expect(quranRubStarts.length, 240);
    expect(quranHizbMarkersByPage.length, 240);
    for (var hizb = 1; hizb <= 60; hizb++) {
      expect(quranHizbMarkersByPage.values.where((m) => m.hizb == hizb)
        .map((m) => m.quarter).toSet(), {0, 1, 2, 3});
    }
  });
  test('reference page 410 is three quarters of hizb 41', () {
    final marker = quranHizbMarkersByPage[410]!;
    expect(marker.hizb, 41);
    expect(marker.quarter, 3);
    expect(marker.fraction, '٣/٤');
    expect(quranHizbMarkersByPage[51]!.hizb, 6);
    expect(quranHizbMarkersByPage[51]!.quarter, 0);
  });
  test('page digits and juz names use the requested Arabic notation', () {
    expect(quranIndicDigits(410), '٤١٠');
    expect(quranIndicDigits(604), '٦٠٤');
    expect(quranJuzName(1), 'الجزء الأول');
    expect(quranJuzName(12), 'الجزء الثاني عشر');
    expect(quranJuzName(21), 'الجزء الحادي والعشرون');
    expect(quranJuzName(30), 'الجزء الثلاثون');
    expect(() => quranJuzName(0), throwsRangeError);
    expect(() => quranJuzName(31), throwsRangeError);
  });
}
