import 'dart:convert';
import '../../utils/bounded_async_cache.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'audio_models.dart';
import 'audio_catalog.dart';

class QuranAudioAssets {
  static const maxCachedTimings = 24;
  static final _cache = BoundedAsyncCache<String, QuranAudioTimings>(
    maxCachedTimings,
  );
  static Future<QuranAudioTimings> load(QuranReciter reader, int surah) {
    const bundled = {118, 112, 53, 30, 54, 31, 1};
    final key = bundled.contains(reader.id)
        ? '${reader.id}:bundled'
        : '${reader.id}:$surah';
    return _cache.get(key, () async {
      if (bundled.contains(reader.id)) {
        final raw =
            jsonDecode(
                  await rootBundle.loadString(
                    'assets/quran_audio/timings_${reader.id}.json',
                  ),
                )
                as Map<String, dynamic>;
        if (raw['read'] != reader.id) {
          throw const FormatException('Recording mismatch');
        }
        return QuranAudioTimings.fromJson(raw);
      }
      if (reader.timingId == null) {
        throw const FormatException('Timing unavailable');
      }
      final dir = await getApplicationSupportDirectory();
      final file = File(
        '${dir.path}/quran_timings_v2/${reader.id}_$surah.json',
      );
      if (await file.exists()) {
        try {
          return QuranAudioTimings.fromJson(
            jsonDecode(await file.readAsString()) as Map<String, dynamic>,
          );
        } catch (_) {
          await file.delete();
        }
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20);
      try {
        final request = await client.getUrl(
          Uri.https('mp3quran.net', '/api/v3/ayat_timing', {
            'surah': '$surah',
            'read': '${reader.timingId}',
          }),
        );
        final response = await request.close().timeout(
          const Duration(seconds: 30),
        );
        if (response.statusCode != 200) {
          throw const HttpException('Unable to load timings');
        }
        final rows =
            jsonDecode(
                  await utf8.decoder
                      .bind(response)
                      .join()
                      .timeout(const Duration(seconds: 30)),
                )
                as List;
        final byAyah = <int, List<int>>{};
        for (final raw in rows) {
          final row = raw as Map;
          final ayah = int.parse('${row['ayah']}');
          if (byAyah.containsKey(ayah)) {
            throw const FormatException('Duplicate ayah');
          }
          byAyah[ayah] = [
            int.parse('${row['start_time']}'),
            int.parse('${row['end_time']}'),
          ];
        }
        final keys = byAyah.keys.toList()..sort();
        for (var i = 0; i < keys.length; i++) {
          if (keys[i] != i + 1) throw const FormatException('Missing ayah');
        }
        final raw = <String, dynamic>{
          'surahs': {'$surah': keys.map((k) => byAyah[k]).toList()},
        };
        final parsed = QuranAudioTimings.fromJson(raw);
        await file.parent.create(recursive: true);
        final staging = await Directory(file.parent.path).createTemp('timing_');
        final temp = File('${staging.path}/data.json');
        try {
          await temp.writeAsString(jsonEncode(raw), flush: true);
          if (!await file.exists()) {
            try {
              await temp.rename(file.path);
            } on FileSystemException {
              if (!await file.exists()) rethrow;
            }
          }
        } finally {
          if (await staging.exists()) await staging.delete(recursive: true);
        }
        return parsed;
      } finally {
        client.close(force: true);
      }
    });
  }
}
