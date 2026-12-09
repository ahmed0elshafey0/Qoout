import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every prayer (Fajr included) uses the same exact alarm and can be recovered after a reboot', () {
    final native = File(
      'android/app/src/main/kotlin/com/example/dhikr_app/AdhanAlarmScheduler.kt',
    ).readAsStringSync();
    expect(native, contains('AlarmManager.AlarmClockInfo(at, null)'));
    expect(native, isNot(contains('SHOW_NEXT_PRAYER')));
    expect(native, contains('manager.setAndAllowWhileIdle('));
    expect(native, contains('fun restoreSchedules('));
    expect(native, contains('fun scheduleStatus('));
    expect(native, isNot(contains('fajrCount')));
  });

  test('native reconciliation also runs when the Flutter calendar is current', () {
    const dir = 'android/app/src/main/kotlin/com/example/dhikr_app';
    final service = File('$dir/ScheduleRefreshService.kt').readAsStringSync();
    final rolling = File('$dir/RollingSchedule.kt').readAsStringSync();
    expect(service.indexOf('RollingSchedule.reconcileJob(app)'), greaterThan(0));
    expect(service.indexOf('RollingSchedule.reconcileJob(app)'),
        lessThan(service.indexOf('if (calendarDue(applicationContext))')));
    expect(rolling, contains('topUp(c, force = missed)'));
    expect(rolling, contains('AdhanAlarmScheduler.rearmNext(c)'));
  });

  test('headless engine registers JNI before starting the schedule isolate', () {
    final service = File(
      'android/app/src/main/kotlin/com/example/dhikr_app/ScheduleRefreshService.kt',
    ).readAsStringSync();
    final jni = service.indexOf('plugins.add(com.github.dart_lang.jni.JniPlugin())');
    expect(jni, greaterThanOrEqualTo(0));
    expect(service.indexOf('flutter.dartExecutor.executeDartEntrypoint('), greaterThan(jni));
  });

  test('obsolete playback channel cannot silence the selected adhan voice', () {
    final controller = File(
      'android/app/src/main/kotlin/com/example/dhikr_app/AdhanNotificationController.kt',
    ).readAsStringSync();
    expect(controller, isNot(contains('getNotificationChannel("qoout_adhan_long_playback_v1")')));
    expect(controller, contains('qoout_adhan_long_v5_'));
    expect(controller, contains('getNotificationChannel(channelId)'));
    expect(controller, contains('channel.sound == null'));
    expect(controller, contains('channelSettings = channelId'));
  });

  test('boot has a single manifest receiver with an urgent native restore and a durable job', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, isNot(contains('<receiver android:name="com.example.dhikr_app.AdhanBootReceiver"')));
    expect(manifest, contains('com.example.dhikr_app.DhikrReminderClockReceiver'));
    final scheduler = File('android/app/src/main/kotlin/com/example/dhikr_app/DhikrReminderScheduler.kt').readAsStringSync();
    expect(scheduler, contains('BootScheduleRestoreJob.enqueue('));
    expect(scheduler, contains('val pending = goAsync()'));
    expect(scheduler, contains('AdhanAlarmScheduler.restoreUpcoming(app)'));
  });

  test('foreground playback is available in normal ringer mode with no Fajr special case', () {
    final controller = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanNotificationController.kt').readAsStringSync();
    expect(controller, isNot(contains('reliableFajr')));
    expect(controller, contains('AdhanPlaybackService.startPlayback('));
    expect(controller, contains('audio.ringerMode != AudioManager.RINGER_MODE_NORMAL'));
  });
}
