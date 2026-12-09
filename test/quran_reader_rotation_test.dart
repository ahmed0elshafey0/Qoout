import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran/qcf_quran.dart';
// ignore: implementation_imports
import 'package:qcf_quran/src/qcf_page.dart' show QcfPage;
import 'package:qoout/pages/quran_home_page.dart';
import 'package:qoout/quran/page_viewport.dart';
import 'package:qoout/quran/reader_drawer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('reader keeps the index destination across both rotations', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(
      home: QuranReaderPage(initialPage: 300, initialDrawerTab: 0),
    ));
    await tester.pumpAndSettle();
    final target = getPageNumber(112, 1);
    expect(target, 604);
    final row = find.text(getSurahNameArabic(112));
    final indexList = find.descendant(
      of: find.byType(QuranReaderDrawer),
      matching: find.byType(ListView),
    ).first;
    await tester.scrollUntilVisible(row, 480, scrollable: find.descendant(
      of: indexList, matching: find.byType(Scrollable),
    ).first);
    await tester.tap(row);
    await tester.pump();
    await tester.pumpAndSettle();

    void expectCurrentPage() {
      final pager = tester.widget<PageView>(find.descendant(
        of: find.byType(PageviewQuran),
        matching: find.byType(PageView),
      ));
      expect(pager.controller!.page, target - 1);
      final pageFinder = find.byWidgetPredicate((w) => w is QcfPage && w.pageNumber == target);
      final glyphs = getVerseQCF(112, 1, verseEndSymbol: true).replaceAll(RegExp(r'[\s\u200A]'), '');
      final verseText = find.descendant(of: pageFinder, matching: find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().replaceAll(RegExp(r'[\s\u200A]'), '').contains(glyphs),
      ));
      expect(verseText, findsWidgets);
      final visible = tester.getRect(find.byType(QuranPageViewport));
      expect(tester.getRect(verseText.first).overlaps(visible), isTrue);
      expect(tester.widget<QuranPageViewport>(find.byType(QuranPageViewport)).page, target);
    }

    expectCurrentPage();
    for (final size in [const Size(800, 400), const Size(400, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expectCurrentPage();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
