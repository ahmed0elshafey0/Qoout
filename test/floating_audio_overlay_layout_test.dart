import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/radio/radio_page.dart';

void main() {
  testWidgets('radio station catalog keeps its full body and a small floating player', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const station = IslamicRadioStation(
      777, 'إذاعة الاختبار', 'https://example.org/live-stream',
    );
    final audio = QuranAudioController.instance;
    // Avoid networking in the test: simulate a paused radio session.
    audio.active = false;
    audio.radioActive = true;
    audio.radioStationName = station.name;
    audio.radioStreamUrl = station.url;
    audio.playing = false;
    audio.loading = false;
    audio.error = null;

    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      home: RadioStationsPage(
        category: RadioCategory.live,
        stations: [station],
      ),
    ));
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.bottomNavigationBar, isNull,
        reason: 'The player must not reserve an opaque navigation region');
    final pill = find.byKey(const ValueKey('global-audio-pill-surface'));
    expect(pill, findsOneWidget);
    final rect = tester.getRect(pill);
    expect(rect.height, 58);
    expect(rect.width, closeTo(390 * 2 / 3, 2));
    expect(rect.top, greaterThan(600));
    expect(find.text(station.name), findsWidgets);

    // A list control near the top remains interactive while the radio plays.
    final search = find.byType(TextField);
    await tester.tap(search);
    await tester.enterText(search, 'غير موجود');
    await tester.pump();
    expect(find.text('لا توجد إذاعات مطابقة'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    audio.radioActive = false;
    audio.radioStationName = null;
    audio.radioStreamUrl = null;
  });
}
