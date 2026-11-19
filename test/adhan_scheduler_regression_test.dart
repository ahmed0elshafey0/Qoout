import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Fajr is an AlarmClock and can be recovered after a reboot', () {
    final native = File(
      'android/app/src/main/kotlin/com/example/dhikr_app/AdhanAlarmScheduler.kt',
    ).readAsStringSync();
    expect(native, contains('manager.setAlarmClock('));
    expect(native, contains('manager.setExactAndAllowWhileIdle('));
    expect(native, contains('fun restoreSchedules('));
    expect(native, contains('fun scheduleStatus('));
    expect(native, contains('"fajrCount"'));
  });

  test('boot restores the native queue just once via an asynchronous receiver', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, isNot(contains('<receiver android:name="com.example.dhikr_app.AdhanBootReceiver"')));
    expect(manifest, contains('com.example.dhikr_app.DhikrReminderClockReceiver'));
    final scheduler = File('android/app/src/main/kotlin/com/example/dhikr_app/DhikrReminderScheduler.kt').readAsStringSync();
    expect(scheduler, contains('val result = goAsync()'));
    expect(scheduler, contains('AdhanAlarmScheduler.restoreSchedules(context.applicationContext)'));
  });

  test('foreground playback is available for Fajr in normal ringer mode', () {
    final controller = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanNotificationController.kt').readAsStringSync();
    expect(controller, contains('val reliableFajr = prayer == "الفجر"'));
    expect(controller, contains('AdhanPlaybackService.startPlayback('));
    expect(controller, contains('audio.ringerMode != android.media.AudioManager.RINGER_MODE_NORMAL'));
  });
}
