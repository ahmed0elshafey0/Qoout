import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/radio/radio_page.dart';

void main() {
  testWidgets('radio player has three ordered controls and inline volume', (tester) async {
    final audio = QuranAudioController.instance;
    const station = IslamicRadioStation(1, 'اختبار الإذاعة', 'https://example.org/live');
    // Mark the station as already selected so initState does not attempt to
    // fetch a real live stream during this widget-layout test.
    audio.active = false;
    audio.radioActive = true;
    audio.radioStationName = station.name;
    audio.radioStreamUrl = station.url;
    audio.playing = false;
    audio.loading = false;
    audio.error = null;

    await tester.pumpWidget(const MaterialApp(home: RadioPlayerDetailsPage(station: station)));
    await tester.pump();
    final stop = find.byKey(const ValueKey('radio-stop'));
    final play = find.byKey(const ValueKey('radio-play'));
    final pause = find.byKey(const ValueKey('radio-pause'));
    expect(stop, findsOneWidget);
    expect(play, findsOneWidget);
    expect(pause, findsOneWidget);
    expect(find.byKey(const ValueKey('radio-volume-slider')), findsOneWidget);
    expect(tester.getCenter(stop).dx, greaterThan(tester.getCenter(play).dx));
    expect(tester.getCenter(play).dx, greaterThan(tester.getCenter(pause).dx));
    // The old volume-toggle button and detached volume panel are gone.
    expect(find.byKey(const ValueKey('radio-volume-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('radio-volume-panel')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    audio.radioActive = false;
    audio.radioStationName = null;
    audio.radioStreamUrl = null;
  });
}
