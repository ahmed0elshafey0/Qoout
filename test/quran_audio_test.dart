import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/app_localizations.dart';
import 'package:qoout/quran/audio/audio_catalog.dart';
import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/quran/audio/audio_models.dart';
import 'package:qoout/quran/audio/audio_pages.dart';
import 'package:qoout/quran/audio/audio_player_bar.dart';
import 'package:qoout/quran/reader_palette.dart';
import '../tool/check_quran_audio.dart' as checks;

void main() {
  test(
    'all bundled recordings, verse boundaries and playback range rules',
    checks.main,
  );
  test('catalog IDs are unique and bundled recordings match', () {
    expect(quranReciters.first.id, 118);
    expect(quranReciters.map((r) => r.id).toSet().length, quranReciters.length);
    expect(quranReciterById(null).id, 118);
    expect(quranReciterById(999).id, 118);
    for (final r in quranReciters) {
      expect(r.url(1), endsWith('/001.mp3'));
      if (!{118, 112, 53, 30, 54, 31, 1}.contains(r.id)) continue;
      final raw =
          jsonDecode(
                File(
                  'assets/quran_audio/timings_${r.id}.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      expect(raw['read'], r.id);
    }
  });

  for (final dark in [false, true]) {
    testWidgets(
      'compact and expanded audio bars fit narrow widths (dark=$dark)',
      (tester) async {
        appLanguage.value = 'ar';
        final c = QuranAudioController.instance;
        addTearDown(() {
          c.active = false;
          c.current = null;
          c.range = null;
          c.error = null;
        });
        Future<void> show() => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.3),
                  ),
                  child: SizedBox(
                    width: 256,
                    child: QuranAudioPlayerBar(
                      palette: QuranReaderPalette(dark),
                      pageStart: AudioVerse(1, 1),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await show();
        expect(find.text('محمود خليل الحصري'), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.active = true;
        c.current = AudioVerse(1, 1);
        c.range = AudioRange.surah(c.current!);
        c.duration = const Duration(seconds: 30);
        c.position = const Duration(seconds: 15);
        await show();
        expect(find.byIcon(Icons.more_horiz), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'reciter list is immediate and contains the approved final reader',
    (tester) async {
      appLanguage.value = 'ar';
      await tester.pumpWidget(
        MaterialApp(
          home: QuranRecitersPage(
            palette: const QuranReaderPalette(true),
            pageStart: AudioVerse(1, 1),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('محمود خليل الحصري'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('سعد الغامدي'), 250);
      expect(find.text('سعد الغامدي'), findsOneWidget);
      expect(find.textContaining('مشاري'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('choosing a reader saves it without starting playback', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final c = QuranAudioController.instance;
    await c.prepare();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => QuranRecitersPage(
                    palette: const QuranReaderPalette(false),
                    pageStart: AudioVerse(1, 1),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('سعد الغامدي'), 250);
    await tester.tap(find.text('سعد الغامدي'));
    await tester.pumpAndSettle();
    expect(c.reciter.id, 30);
    expect(c.active, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getInt('quran_audio_reader_v1'),
      30,
    );
    expect(tester.takeException(), isNull);
    await c.selectReciter(quranReciters.first);
  });
}
