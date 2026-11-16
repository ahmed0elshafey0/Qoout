import 'dart:io';

import 'package:flutter/services.dart';

class QooutDeviceInfo {
  const QooutDeviceInfo({
    required this.manufacturer,
    required this.brand,
    required this.model,
    required this.systemVersion,
    required this.timezoneId,
  });

  final String manufacturer;
  final String brand;
  final String model;
  final String systemVersion;
  final String timezoneId;

  static const MethodChannel _channel = MethodChannel('com.qoout/background');

  /// Android Build fields need no phone/device-ID permission. Read afresh so a
  /// changed time zone is visible on resume and in the next support report.
  static Future<QooutDeviceInfo> read() async {
    Map<String, dynamic>? data;
    if (Platform.isAndroid) {
      try {
        data = await _channel.invokeMapMethod<String, dynamic>('getDeviceInfo');
      } on MissingPluginException {
        // Keep feedback usable on unsupported platforms and older test hosts.
      } on PlatformException {
        // Device information must never prevent the user from reporting a bug.
      }
    }
    String value(String key, String fallback) {
      final result = data?[key]?.toString().trim() ?? '';
      return result.isEmpty ? fallback : result;
    }
    return QooutDeviceInfo(
      manufacturer: value('manufacturer', 'Unknown'),
      brand: value('brand', 'Unknown'),
      model: value('model', Platform.operatingSystem),
      systemVersion: value('systemVersion', Platform.operatingSystemVersion),
      timezoneId: value('timezoneId', ''),
    );
  }
}
