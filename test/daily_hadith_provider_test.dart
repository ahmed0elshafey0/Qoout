import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/daily_hadith_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('shares one parsed daily-hadith future across app surfaces', () async {
    final firstRequest = loadDailyHadiths();
    final secondRequest = loadDailyHadiths();

    expect(identical(firstRequest, secondRequest), isTrue);
    final rows = await firstRequest;
    expect(rows.length, 199);
    expect(rows.first.source, 'حديث رقم (1)');
  });

  test('loads the supplied hadith JSON without empty-matn rows', () async {
    final raw = await rootBundle.loadString('assets/data/ahadith.json');
    final rows = parseProvidedDailyHadiths(jsonDecode(raw));

    expect(rows.length, 199);
    expect(rows.first.source, 'حديث رقم (1)');
    expect(rows.first.grade, 'صحيح');
    expect(rows.first.gradeDetails, contains('رواه البخاري ومسلم'));
    expect(rows.first.text, contains('الأَعْمَالُ بِالنِّيَّاتِ'));
    expect(rows.first.attribution, contains('عمر بن الخطاب'));
    expect(rows.first.scholar, contains('ابن حجر'));
    expect(rows.any((row) => row.source == 'حديث رقم (57)'), isFalse);

    final funeralHadith = rows.singleWhere((row) => row.source == 'حديث رقم (185)');
    expect(funeralHadith.text, contains('بِالْجِنَازَةِ'));
    expect(funeralHadith.lesson, contains('تعجيل تجهيز الجنازة'));
    expect(funeralHadith.lesson, isNot(contains('ليلة القدر')));
  });

  group('isUsableDailyHadithText', () {
    test('rejects a chain-only record ending with a reference to another hadith', () {
      const chainOnly =
          'وَحَدَّثَنِي مُحَمَّدُ بْنُ حَاتِمٍ، وَعَبْدُ الرَّحْمَنِ بْنُ بِشْرٍ، '
          'قَالاَ حَدَّثَنَا بَهْزٌ، حَدَّثَنَا شُعْبَةُ، عَنْ مُوسَى بْنِ طَلْحَةَ، '
          'عَنْ أَبِي أَيُّوبَ، عَنِ النَّبِيِّ صلى الله عليه وسلم بِمِثْلِ هَذَا الْحَدِيثِ.';

      expect(isUsableDailyHadithText(chainOnly), isFalse);
    });

    test('rejects a trailing matn-variant reference such as بمثله', () {
      const variantOnly =
          'حدثنا فلان عن أبي هريرة قال قال رسول الله صلى الله عليه وسلم بمثله.';

      expect(isUsableDailyHadithText(variantOnly), isFalse);
    });

    test('keeps a complete matn even when the source adds a variant note', () {
      const completeWithVariantNote =
          'عن أبي هريرة قال قال رسول الله صلى الله عليه وسلم: '
          'من كان يؤمن بالله واليوم الآخر فليقل خيرًا أو ليصمت، ثم ذكر بمثله.';

      expect(isUsableDailyHadithText(completeWithVariantNote), isTrue);
    });

    test('keeps a report with an actual prophetic statement', () {
      const completeHadith =
          'عن أبي هريرة رضي الله عنه قال قال رسول الله صلى الله عليه وسلم: '
          'من كان يؤمن بالله واليوم الآخر فليقل خيرًا أو ليصمت.';

      expect(isUsableDailyHadithText(completeHadith), isTrue);
    });
  });
}
