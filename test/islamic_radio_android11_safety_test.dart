import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/radio/radio_page.dart';

void main() {
  test('radio uses native stop and lets Android select valid compact slots', () {
    final code = File('lib/quran/audio/audio_engine.dart').readAsStringSync();
    final start = code.indexOf('if (c.radioActive)', code.indexOf('void _broadcast('));
    expect(start, greaterThanOrEqualTo(0));
    final end = code.indexOf('return;', start);
    final radio = code.substring(start, end);
    expect(radio, contains('action: MediaAction.stop'));
    expect(radio, isNot(contains('MediaControl.custom(')));
    expect(radio, isNot(contains('androidCompactActionIndices:')));
  });

  testWidgets('Opening the radio catalogue and station page is playback-free',
      (tester) async {
    const station = IslamicRadioStation(
      1,
      'إذاعة القرآن الكريم',
      'https://example.org/radio',
    );
    var requests = 0;
    final stations = Completer<List<IslamicRadioStation>>();
    await tester.pumpWidget(MaterialApp(
      home: IslamicRadioPage(
        loadStations: ({required bool refresh}) {
          requests++;
          return stations.future;
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('الراديو اللايف'), findsOneWidget);
    expect(QuranAudioController.instance.radioActive, isFalse);

    expect(requests, 0);
    await tester.tap(find.text('الراديو اللايف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(requests, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    stations.complete([station]);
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
        loadStations: ({required bool refresh}) async {
          throw const FormatException('test failure');
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر تحميل الإذاعات'), findsNothing);
    await tester.tap(find.text(RadioCategory.live.titleAr));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر تحميل الإذاعات'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });
}
