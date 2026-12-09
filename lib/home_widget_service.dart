import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

/// Sends the latest app data to the native Android home-screen widgets.
/// The Android widgets render with RemoteViews and remain visible when Flutter
/// is not running; this service only refreshes their cached content.
class QooutHomeWidgetService {
  QooutHomeWidgetService._();

  static const MethodChannel _channel = MethodChannel('com.qoout/home_widgets');

  static Future<void> refreshPrayerTimes() async {
    try {
      await _channel.invokeMethod<void>('refreshPrayerTimes');
    } on PlatformException catch (error) {
      debugPrint('Qoout prayer times widget update skipped: ${error.message}');
    } on MissingPluginException {
      // This platform may not provide home-screen widgets.
    }
  }

  static Future<void> refreshNumberFormatting() async {
    try {
      await _channel.invokeMethod<void>('refreshNumberFormatting');
    } on PlatformException catch (error) {
      debugPrint('Qoout widget number formatting update skipped: ${error.message}');
    } on MissingPluginException {
      // This platform may not provide home-screen widgets.
    }
  }

  static Future<void> updateDailyHadith({
    required String text,
    required String explanation,
    required String reference,
    required String grade,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateDailyHadith', {
        'text': text,
        'explanation': explanation,
        'reference': reference,
        'grade': grade,
      });
    } on PlatformException catch (error) {
      // ignore: avoid_print
      debugPrint('Qoout hadith widget update skipped: ${error.message}');
    } on MissingPluginException {
      // Non-Android platforms do not register this channel.
    }
  }
}
