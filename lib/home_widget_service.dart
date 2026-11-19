import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

/// Sends the latest app data to the native Android home-screen widgets.
/// The Android widgets render with RemoteViews and remain visible when Flutter
/// is not running; this service only refreshes their cached content.
class QooutHomeWidgetService {
  QooutHomeWidgetService._();

  static const MethodChannel _channel = MethodChannel('com.qoout/home_widgets');

  static Future<void> updateDashboard({
    required String date,
    required String hijriDate,
    required String dailyQuote,
    required String quoteSource,
    required int dhikrCount,
    required String nextPrayer,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateDashboard', {
        'date': date,
        'hijriDate': hijriDate,
        'dailyQuote': dailyQuote,
        'quoteSource': quoteSource,
        'dhikrCount': dhikrCount,
        'nextPrayer': nextPrayer,
      });
    } on PlatformException catch (error) {
      // Home-screen widgets are an optional surface; never block the app UI.
      // ignore: avoid_print
      debugPrint('Qoout dashboard widget update skipped: ${error.message}');
    } on MissingPluginException {
      // Non-Android platforms do not register this channel.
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

  static Future<void> updatePrayerTimes({
    required String date,
    required String fajr,
    required String dhuhr,
    required String asr,
    required String maghrib,
    required String isha,
    required String nextPrayer,
  }) async {
    try {
      await _channel.invokeMethod<void>('updatePrayerTimes', {
        'date': date,
        'fajr': fajr,
        'dhuhr': dhuhr,
        'asr': asr,
        'maghrib': maghrib,
        'isha': isha,
        'nextPrayer': nextPrayer,
      });
    } on PlatformException catch (error) {
      // ignore: avoid_print
      debugPrint('Qoout prayer widget update skipped: ${error.message}');
    } on MissingPluginException {
      // Non-Android platforms do not register this channel.
    }
  }
}
