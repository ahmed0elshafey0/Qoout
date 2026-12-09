import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/hadith_library.dart';

void main() {
  const bukhari = HadithBook(
    id: 'bukhari', group: 'the_9_books',
    title: 'صَحِيحُ البُخَارِيّ', author: 'محمد بن إسماعيل البخاري',
    englishTitle: 'Sahih al-Bukhari', englishAuthor: 'Muhammad ibn Ismail al-Bukhari',
    bookId: 1, chapters: {},
  );

  test('book management search ignores Arabic marks and alif variants', () {
    expect(matchesBookCatalogQuery(bukhari, 'صحيح البخاري'), isTrue);
    expect(matchesBookCatalogQuery(bukhari, 'اسماعيل'), isTrue);
    expect(matchesBookCatalogQuery(bukhari, 'إسماعيل محمد'), isTrue);
  });

  test('matches English names, authors and identifiers regardless of case', () {
    expect(matchesBookCatalogQuery(bukhari, 'BUKHARI'), isTrue);
    expect(matchesBookCatalogQuery(bukhari, 'sahih ismail'), isTrue);
    expect(matchesBookCatalogQuery(bukhari, '  '), isTrue);
    expect(matchesBookCatalogQuery(bukhari, 'غير موجود'), isFalse);
  });
}
