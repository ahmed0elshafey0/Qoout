import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran/qcf_quran.dart';

void main() {
  group('QCF Quran data', () {
    test('exposes the complete 604-page Mushaf', () {
      expect(totalPagesCount, 604);
      expect(totalSurahCount, 114);
      expect(totalVerseCount, 6236);
    });

    test('maps known surahs and ayahs to their Madani page', () {
      expect(getPageNumber(1, 1), 1);
      expect(getPageNumber(2, 255), 42);
      expect(getSurahNameArabic(114), 'الناس');
      expect(getVerseCount(1), 7);
    });

    test('returns page ranges and Arabic text for a known ayah', () {
      expect(getPageData(1), isNotEmpty);
      // QCF's Uthmani text uses Quranic open sukun U+06E1 here.
      expect(getVerse(1, 1), contains('بِسۡمِ'));
      expect(getVerseQCF(1, 1), isNotEmpty);
      expect(getVerseNumberQCF(1, 1), isNotEmpty);
    });

    test('keeps direct page lookup consistent for known verses', () {
      expect(getPageNumber(1, 1), 1);
      expect(getPageNumber(2, 255), 42);
      expect(getPageNumber(114, 6), 604);
      expect(getVerse(2, 255), isNotEmpty);
    });
  });
}
