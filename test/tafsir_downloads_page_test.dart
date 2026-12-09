import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/quran/reader_palette.dart';
import 'package:qoout/tafsir/tafsir_catalog.dart';
import 'package:qoout/tafsir/tafsir_downloads_page.dart';
import 'package:qoout/tafsir/tafsir_store.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('bundled catalogue opens without network/spinner and uses reader theme ($dark)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = (await tester.runAsync(() => Directory.systemTemp.createTemp('qoout_tafsir_ui_')))!;
      final store = TafsirStore(directory: root);
      await tester.runAsync(store.load);
      await tester.pumpWidget(MaterialApp(home: TafsirDownloadsPage(
        store: store, palette: QuranReaderPalette(dark))));
      await tester.pumpAndSettle();
      expect(find.text(tafsirCatalog.first.title), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        dark ? const Color(0xFF19191B) : const Color(0xFFFFF9F1));
      expect(store.transfer, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async { await store.close(); await root.delete(recursive: true); });
      store.dispose();
    });
  }
}
