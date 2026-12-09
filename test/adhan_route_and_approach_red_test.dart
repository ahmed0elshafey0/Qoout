import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('continuous adhan uses alarm volume and observes the ringer mode', () {
    final screen = File('lib/azan_settings_page.dart').readAsStringSync();
    final bridge = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanNotificationController.kt')
        .readAsStringSync();
    final player = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanPlaybackService.kt')
        .readAsStringSync();
    expect(screen, contains("String _delivery = 'notification'"));
    expect(screen, isNot(contains('adhan_output_media')));
    expect(bridge, contains('AudioManager.STREAM_NOTIFICATION else AudioManager.STREAM_ALARM'));
    expect(bridge, contains('audio.ringerMode != AudioManager.RINGER_MODE_NORMAL'));
    expect(player, contains('AudioAttributes.USAGE_ALARM'));
    expect(player, isNot(contains('AudioAttributes.USAGE_MEDIA')));
    expect(player, contains('audio.ringerMode != AudioManager.RINGER_MODE_NORMAL'));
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
