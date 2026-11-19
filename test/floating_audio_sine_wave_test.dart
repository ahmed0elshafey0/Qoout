import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/widgets/qoout_mini_audio_wave.dart';

void main() {
  testWidgets('floating mini sine wave follows playback state', (tester) async {
    Widget view(bool playing) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: QooutMiniAudioWave(
            playing: playing,
            color: const Color(0xFF166A46),
          ),
        ),
      ),
    );

    await tester.pumpWidget(view(false));
    expect(find.byKey(const ValueKey('global-audio-sine-wave')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(view(true));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(view(false));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
  });
}
