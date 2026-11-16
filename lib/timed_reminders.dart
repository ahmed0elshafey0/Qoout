import 'dart:io';
import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

/// One bridge and one replacement transaction per reminder group.
class TimedReminders {
  static const channel = MethodChannel('com.qoout/background');
  static Map<String, Object> event(
          {required int id,
          required tz.TZDateTime when,
          required String title,
          required String body,
          required String channelId,
          required String channelName,
          String payload = 'home',
          Duration maxDelay = const Duration(minutes: 10)}) =>
      {
        'id': id,
        'year': when.year,
        'month': when.month,
        'day': when.day,
        'hour': when.hour,
        'minute': when.minute,
        'title': title,
        'body': body,
        'channelId': channelId,
        'channelName': channelName,
        'payload': payload,
        'maxDelayMs': maxDelay.inMilliseconds.clamp(1, 1800000),
      };
  static Future<void> replace(
      String group, List<Map<String, Object>> events) async {
    if (Platform.isAndroid) {
      await channel.invokeMethod<int>(
          'replaceDhikrReminders', {'group': group, 'events': events});
    }
  }
}
