import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:qoout/background_reliability.dart';
import 'package:qoout/main.dart';
import 'package:qoout/quran/audio/audio_engine.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/widgets/qoout_floating_audio_bar.dart';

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

  testWidgets('About hides diagnostics until seven consecutive version taps',
      (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Qoout',
      packageName: 'com.example.dhikr_app',
      version: '1.6.22',
      buildNumber: '256',
      buildSignature: '',
    );
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const AboutAppPage()),
            ),
            child: const Text('Open About'),
          ),
        ),
      ),
    ));

    final version = find.byKey(const ValueKey('about-installed-version'));
    final diagnostics =
        find.byKey(const ValueKey('about-technical-diagnostics-link'));

    Future<void> openAbout() async {
      await tester.tap(find.text('Open About'));
      await tester.pumpAndSettle();
    }

    Future<void> tapVersion(int count) async {
      for (var tap = 0; tap < count; tap++) {
        await tester.tap(version);
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await openAbout();
    expect(diagnostics, findsNothing);
    await tapVersion(6);
    expect(diagnostics, findsNothing);

    await tester.pump(const Duration(seconds: 3));
    await tapVersion(1);
    expect(diagnostics, findsNothing);
    await tapVersion(6);
    expect(diagnostics, findsOneWidget);

    await tester.tap(diagnostics);
    await tester.pumpAndSettle();
    expect(find.byType(TechnicalDiagnosticsPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(diagnostics, findsNothing);

    await tapVersion(7);
    expect(diagnostics, findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openAbout();
    expect(diagnostics, findsNothing);
  });
}
