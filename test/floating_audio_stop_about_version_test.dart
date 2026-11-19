import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../lib/main.dart';
import '../lib/quran/audio/audio_engine.dart';
import '../lib/radio/radio_catalog.dart';
import '../lib/widgets/qoout_floating_audio_bar.dart';

void main() {
  testWidgets('radio and Quran floating bars have a stop control on the far left',
      (tester) async {
    final audio = QuranAudioController.instance;
    audio.active = false;
    audio.radioActive = true;
    audio.radioStationName = 'اختبار الإذاعة';
    audio.radioStreamUrl = 'https://example.org/radio';
    audio.playing = false;
    audio.loading = false;
    audio.error = null;

    final bar = QooutFloatingAudioBar(
      onOpenQuran: () {},
      onOpenRadio: (IslamicRadioStation station) {},
    );

    // Layout is explicitly RTL for the controls, regardless of locale.
    for (final direction in [TextDirection.rtl, TextDirection.ltr]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Directionality(textDirection: direction, child: bar),
        ),
      ));
      await tester.pump();
      final stop = find.byKey(const ValueKey('global-audio-stop'));
      final toggle = find.byKey(const ValueKey('global-audio-toggle'));
      final open = find.byKey(const ValueKey('global-audio-open'));
      expect(stop, findsOneWidget);
      expect(toggle, findsOneWidget);
      expect(open, findsOneWidget);
      expect(tester.getCenter(stop).dx, lessThan(tester.getCenter(toggle).dx));
      expect(tester.getCenter(stop).dx, lessThan(tester.getCenter(open).dx));
      // The hit areas touch; icon insets produce a 2 dp visible gap.
      expect(tester.getRect(toggle).left - tester.getRect(stop).right,
          closeTo(0, 0.01));
      final pill = find.byKey(const ValueKey('global-audio-pill-surface'));
      final leftInset = find.byKey(const ValueKey('global-audio-left-inset'));
      expect(leftInset, findsOneWidget);
      expect(tester.getSize(leftInset).width, 5);
      expect(tester.getRect(stop).left - tester.getRect(pill).left,
          closeTo(5, 0.1));
    }

    await tester.pumpWidget(const SizedBox.shrink());
    audio.radioActive = false;
    audio.radioStationName = null;
    audio.radioStreamUrl = null;
  });

  testWidgets('About screen shows installed app version and build number',
      (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Qoout',
      packageName: 'com.example.dhikr_app',
      version: '1.5.55',
      buildNumber: '189',
      buildSignature: '',
    );
    await tester.pumpWidget(const MaterialApp(home: AboutAppPage()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('about-installed-version')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('about-version-single-row')),
        findsOneWidget);
    expect(find.text('1.5.55 (189)'), findsOneWidget);
  });
}
