import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/notification_service.dart';

void main() {
  testWidgets(
      'rescheduling reminders preserves the media playback notification',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const notifications =
        MethodChannel('dexterous.com/flutter/local_notifications');
    const timezone = MethodChannel('flutter_timezone');
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getNotificationAppLaunchDetails':
          return {'notificationLaunchedApp': false};
        case 'canScheduleExactNotifications':
          return false;
        case 'pendingNotificationRequests':
          return <dynamic>[];
        default:
          return null;
      }
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        timezone, (_) async => {'identifier': 'Etc/UTC'});
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(notifications, null);
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(timezone, null);
    });
    await DhikrNotifications.instance.rescheduleSavedSettings();
    expect(
        calls.any((c) => c.method == 'cancelAllPendingNotifications'), isTrue);
    expect(calls.any((c) => c.method == 'cancelAll'), isFalse);
    expect(
        calls.any((c) =>
            c.method == 'cancel' &&
            (c.arguments == 1124 ||
                c.arguments is Map && (c.arguments as Map)['id'] == 1124)),
        isFalse);
  });
}
