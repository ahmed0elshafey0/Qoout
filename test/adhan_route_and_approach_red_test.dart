import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('continuous adhan output selection persists and reaches native player', () {
    final screen = File('lib/azan_settings_page.dart').readAsStringSync();
    final bridge = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanNotificationController.kt')
        .readAsStringSync();
    final player = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanPlaybackService.kt')
        .readAsStringSync();
    expect(screen.contains("'qoout_continuous_adhan_audio_route'"), isTrue);
    expect(screen.contains("ValueKey('adhan_output_media')"), isTrue);
    expect(screen.contains("ValueKey('adhan_output_alarm')"), isTrue);
    expect(bridge.contains('flutter.qoout_continuous_adhan_audio_route'), isTrue);
    expect(bridge.contains('audioRoute = audioRoute'), isTrue);
    expect(player.contains('AudioAttributes.USAGE_ALARM'), isTrue);
    expect(player.contains('AudioAttributes.USAGE_MEDIA'), isTrue);
    expect(player.contains('AudioManager.STREAM_ALARM'), isTrue);
  });

  test('approach notification uses red ticking Chronometer in both variants', () {
    final service = File('android/app/src/main/kotlin/com/example/dhikr_app/ReminderSoundService.kt')
        .readAsStringSync();
    final fallback = File('android/app/src/main/kotlin/com/example/dhikr_app/DhikrReminderScheduler.kt')
        .readAsStringSync();
    expect(service.contains('setChronometerCountDown('), isTrue);
    expect(service.contains('setCustomContentView('), isTrue);
    expect(service.contains('setCustomBigContentView('), isTrue);
    expect(fallback.contains('addRedApproachCountdown('), isTrue);
    for (final kind in ['compact', 'expanded']) {
      final xml = File('android/app/src/main/res/layout/qoout_approach_notification_$kind.xml')
          .readAsStringSync();
      expect(xml.contains('<Chronometer'), isTrue);
      expect(xml.contains('android:textColor="#D32F2F"'), isTrue);
    }
  });
}
