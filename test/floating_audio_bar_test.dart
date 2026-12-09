import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/quran/audio/audio_models.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/widgets/qoout_floating_audio_bar.dart';

void main() {
  testWidgets('Mini bar appears only with an audio session and opens its source', (tester) async {
    final audio = QuranAudioController.instance;
    audio.active = false;
    audio.radioActive = false;
    audio.playing = false;
    audio.loading = false;
    audio.error = null;
    var openedRadio = 0;
    var openedQuran = 0;
    IslamicRadioStation? chosen;

    Widget view() => MaterialApp(
      home: Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: QooutFloatingAudioBar(
          onOpenQuran: () => openedQuran++,
          onOpenRadio: (station) { openedRadio++; chosen = station; },
        ),
      ),
    );

    await tester.pumpWidget(view());
    expect(find.byKey(const ValueKey('global-audio-open')), findsNothing);

    // The paused radio remains resumable. Completely stopping hides the bar.
    audio.radioActive = true;
    audio.radioStationName = 'Radio Test';
    audio.radioStreamUrl = 'https://example.org/stream';
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(view());
    expect(find.text('Radio Test'), findsOneWidget);
    expect(find.byKey(const ValueKey('global-audio-toggle')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('global-audio-open')));
    expect(openedRadio, 1);
    expect(chosen?.url, 'https://example.org/stream');

    audio.radioActive = false;
    audio.radioStationName = null;
    audio.radioStreamUrl = null;
    audio.active = true;
    audio.current = AudioVerse(1, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(view());
    expect(find.byKey(const ValueKey('global-audio-open')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('global-audio-open')));
    expect(openedQuran, 1);

    audio.active = false;
    audio.current = null;
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
