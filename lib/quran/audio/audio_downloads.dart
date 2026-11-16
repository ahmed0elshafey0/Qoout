import 'package:flutter/services.dart';

class AudioDownloadStatus {
  AudioDownloadStatus(Map<String, dynamic> raw)
      : state = raw['state'] as String? ?? 'missing',
        bytes = (raw['bytes'] as num?)?.toInt() ?? 0,
        total = (raw['total'] as num?)?.toInt() ?? 0,
        path = raw['path'] as String?,
        reason = raw['reason']?.toString();
  final String state;
  final int bytes, total;
  final String? path, reason;
  double? get progress =>
      total > 0 ? (bytes / total).clamp(0.0, 1.0).toDouble() : null;
}

class QuranAudioDownloads {
  static const channel = MethodChannel('com.qoout/quran_audio_download');
  static Future<AudioDownloadStatus> call(
    String method,
    int reader,
    int surah, {
    String? title,
    String? artist,
  }) async {
    final raw = await channel.invokeMapMethod<String, dynamic>(method, {
      'reader': reader,
      'surah': surah,
      'title': title,
      'artist': artist,
    });
    return AudioDownloadStatus(raw ?? <String, dynamic>{});
  }

  static Future<void> cancel(int reader, int surah) async {
    await channel.invokeMethod<void>('cancel', {
      'reader': reader,
      'surah': surah,
    });
  }
}
