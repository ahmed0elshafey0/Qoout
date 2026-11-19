import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/radio/radio_page.dart';

void main() {
  testWidgets('Opening the radio catalogue and station page is playback-free',
      (tester) async {
    const station = IslamicRadioStation(
      1,
      'إذاعة القرآن الكريم',
      'https://example.org/radio',
    );
    await tester.pumpWidget(MaterialApp(
      home: IslamicRadioPage(
        stationsFuture: Future.value([station]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('الراديو اللايف'), findsOneWidget);
    expect(QuranAudioController.instance.radioActive, isFalse);

    await tester.tap(find.text('الراديو اللايف'));
    await tester.pumpAndSettle();
    expect(find.text(station.name), findsWidgets);
    expect(QuranAudioController.instance.radioActive, isFalse);

    await tester.tap(find.text(station.name).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('radio-play')), findsOneWidget);
    expect(QuranAudioController.instance.radioActive, isFalse);
    // Starting playback must happen only after a deliberate Play tap.
  });

  testWidgets('A failed radio API request displays a retry state',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: IslamicRadioPage(
        stationsFuture: Future<List<IslamicRadioStation>>.error(
          const FormatException('test failure'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر تحميل الإذاعات'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });
}
