import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge to the native Android foreground media-playback service.
/// Scheduled adhan and preview audio continue while Qoout is backgrounded or
/// the screen is off; the persistent notification provides mute and stop controls.
class AdhanAudioService {
  AdhanAudioService._();

  static const MethodChannel _channel = MethodChannel('com.qoout/adhan_audio');
  static VoidCallback? _previewCompleted;
  static ValueChanged<String>? _previewFailed;
  static bool _handlerInstalled = false;

  static void setPreviewCompletedHandler(
    VoidCallback? callback, {
    ValueChanged<String>? onFailed,
  }) {
    _previewCompleted = callback;
    _previewFailed = onFailed;
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'previewCompleted':
          _previewCompleted?.call();
          break;
        case 'previewFailed':
          _previewFailed?.call(call.arguments as String? ?? 'Audio playback failed');
          break;
      }
    });
  }

  static Future<Set<String>> getAvailableVoices() async {
    final voices = await _channel.invokeListMethod<String>('getAvailableAdhanVoices');
    return voices?.toSet() ?? <String>{};
  }

  static Future<void> scheduleAlarms(List<Map<String, Object>> alarms) async {
    await _channel.invokeMethod<void>('scheduleAdhanAlarms', {'alarms': alarms});
  }


  static Future<void> updateAlarms(
    List<Map<String, Object>> alarms, {
    required List<int> replaceIds,
  }) async {
    await _channel.invokeMethod<void>('updateAdhanAlarms', {
      'alarms': alarms,
      'replaceIds': replaceIds,
    });
  }

  static Future<void> cancelAlarms() async {
    await _channel.invokeMethod<void>('cancelAdhanAlarms');
  }

  static Future<void> preview({required String voice, required String prayerAr}) async {
    await _channel.invokeMethod<void>('previewAdhan', {
      'voice': voice,
      'prayer': prayerAr,
    });
  }

  static Future<void> stopPreview() async {
    await _channel.invokeMethod<void>('stopAdhanPreview');
  }
}
