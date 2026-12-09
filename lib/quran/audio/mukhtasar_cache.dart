import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../tafsir/tafsir_catalog.dart' show quranVerseCounts;

/// Legacy cache/validator for independently verified per-ayah recordings.
/// The published Al-Asmari/Sabir edition has full-surah MP3 files only, so
/// the normal playback path reads an existing complete cache if available,
/// otherwise downloads and caches the full-surah MP3 using MukhtasarSurahCache.
/// This module must never interpret a full-surah MP3 as a single ayah.
class MukhtasarCache {
  MukhtasarCache._();
  static final instance = MukhtasarCache._();
  static const int _parallelDownloads = 4;

  Future<Directory> _surahDirectory(int surah) async {
    final root = await getApplicationSupportDirectory();
    return Directory('${root.path}${Platform.pathSeparator}mukhtasar'
        '${Platform.pathSeparator}sura_$surah');
  }

  String _filename(int surah, int ayah) =>
      '${surah.toString().padLeft(3, '0')}${ayah.toString().padLeft(3, '0')}.mp3';

  /// Only previously verified verse-by-verse downloads can enable tracking.
  /// The published recording by Al-Asmari is not a verse-by-verse source.
  Future<List<File>?> cachedVerseFiles(int surah) => _completeCache(surah);

  Future<List<File>?> _completeCache(int surah) async {
    final directory = await _surahDirectory(surah);
    final manifest = File('${directory.path}${Platform.pathSeparator}complete.json');
    if (!await manifest.exists()) return null;
    try {
      final data = jsonDecode(await manifest.readAsString());
      if (data is! Map || data['surah'] != surah ||
          data['count'] != quranVerseCounts[surah - 1] ||
          data['edition'] is! int) {
        return null;
      }
      final sizes = data['sizes'];
      if (sizes is! List || sizes.length != quranVerseCounts[surah - 1]) {
        return null;
      }
      final files = <File>[];
      for (var ayah = 1; ayah <= sizes.length; ayah++) {
        final file = File('${directory.path}${Platform.pathSeparator}${_filename(surah, ayah)}');
        if (!await file.exists() || sizes[ayah - 1] is! int ||
            await file.length() != sizes[ayah - 1] || sizes[ayah - 1] < 512) {
          return null;
        }
        files.add(file);
      }
      return files;
    } catch (_) {
      return null;
    }
  }

  /// Local data is checked before any networking; offline playback needs no API.
  Future<List<File>> ensureSurah(
    int surah, {
    required void Function(double) onProgress,
    required bool Function() cancelled,
  }) async {
    if (surah < 1 || surah > 114) throw RangeError.range(surah, 1, 114);
    final existing = await _completeCache(surah);
    if (existing != null) {
      onProgress(1);
      return existing;
    }
    if (cancelled()) throw const MukhtasarCancelled();

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final edition = await _findMukhtasarEdition(client);
      if (cancelled()) throw const MukhtasarCancelled();
      final links = await _verseLinks(client, edition, surah);
      if (cancelled()) throw const MukhtasarCancelled();
      final directory = await _surahDirectory(surah);
      await directory.create(recursive: true);
      // Do not trust uncommitted files from an interrupted earlier download.
      final manifest = File('${directory.path}${Platform.pathSeparator}complete.json');
      if (await manifest.exists()) await manifest.delete();
      final count = quranVerseCounts[surah - 1];
      final sizes = List<int>.filled(count, 0);
      var finished = 0;
      var cursor = 1;
      onProgress(0);
      Future<void> worker() async {
        while (true) {
          if (cancelled()) throw const MukhtasarCancelled();
          final ayah = cursor++;
          if (ayah > count) return;
          final destination = File('${directory.path}${Platform.pathSeparator}${_filename(surah, ayah)}');
          final temporary = File('${destination.path}.part');
          try {
            if (await temporary.exists()) await temporary.delete();
            final request = await client.getUrl(links[ayah]!);
            final response = await request.close().timeout(const Duration(seconds: 60));
            if (response.statusCode != HttpStatus.ok) {
              throw HttpException('MP3 download HTTP ${response.statusCode}', uri: links[ayah]);
            }
            final sink = temporary.openWrite();
            var bytes = 0;
            try {
              await for (final chunk in response.timeout(const Duration(seconds: 60))) {
                if (cancelled()) throw const MukhtasarCancelled();
                bytes += chunk.length;
                if (bytes > 40 * 1024 * 1024) {
                  throw const FormatException('Unexpectedly large ayah recording');
                }
                sink.add(chunk);
              }
              await sink.flush();
            } finally {
              await sink.close();
            }
            if (bytes < 512 || (response.contentLength >= 0 &&
                bytes != response.contentLength)) {
              throw const FormatException('Incomplete ayah recording');
            }
            // A CDN error page sometimes arrives as HTTP 200; do not cache
            // HTML or JSON under an .mp3 extension as a completed ayah.
            final header = await temporary.openRead(0, 3).first;
            final mp3Header = header.length >= 3 &&
                (header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33 ||
                    header[0] == 0xFF && (header[1] & 0xE0) == 0xE0);
            if (!mp3Header) {
              throw const FormatException('Invalid MP3 recording');
            }
            if (await destination.exists()) await destination.delete();
            await temporary.rename(destination.path);
            sizes[ayah - 1] = bytes;
            finished++;
            onProgress(finished / count);
          } catch (_) {
            if (await temporary.exists()) await temporary.delete();
            rethrow;
          }
        }
      }

      await Future.wait(List.generate(
          _parallelDownloads, (_) => worker()), eagerError: false);
      if (cancelled()) throw const MukhtasarCancelled();
      if (sizes.any((size) => size < 512)) {
        throw const FormatException('The surah audio download is incomplete');
      }
      // Manifest is committed only after every ayah is fully downloaded.
      await manifest.writeAsString(jsonEncode({
        'surah': surah,
        'edition': edition,
        'count': count,
        'sizes': sizes,
      }), flush: true);
      return (await _completeCache(surah))!;
    } finally {
      client.close(force: true);
    }
  }

  Future<dynamic> _get(HttpClient client, Uri url) async {
    final request = await client.getUrl(url);
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('MP3Quran HTTP ${response.statusCode}', uri: url);
    }
    return jsonDecode(await utf8.decoder.bind(response).join()
        .timeout(const Duration(seconds: 30)));
  }

  Future<int> _findMukhtasarEdition(HttpClient client) async {
    // The catalogue is /tafasir (plural), NOT /tafsir?language=ar.
    final json = await _get(client,
        Uri.https('www.mp3quran.net', '/api/v3/tafasir', {'language': 'ar'}));
    final rows = json is Map ? json['tafasir'] : json;
    if (rows is! List) throw const FormatException('Invalid tafasir catalogue');
    for (final item in rows) {
      if (item is! Map) continue;
      final name = '${item['name'] ?? ''}'.replaceAll('أ', 'ا').replaceAll('إ', 'ا');
      final id = int.tryParse('${item['id']}');
      if (id != null && name.contains('المختصر')) return id;
    }
    // ID 1 is documented as "الخلاصة من تفسير الطبري"; never silently
    // mislabel it "المختصر" or pretend that surah-level audio is verse-level.
    throw const FormatException('Audio Mukhtasar is not in MP3Quran catalogue');
  }

  Future<Map<int, Uri>> _verseLinks(HttpClient client, int edition, int surah) async {
    final json = await _get(client, Uri.https('www.mp3quran.net',
        '/api/v3/tafsir', {
      'tafsir': '$edition', 'sura': '$surah', 'language': 'ar',
    }));
    return parseVerseLinks(json, surah);
  }

  /// Pure parser for the different `soar`/`sora` JSON response layouts.
  /// Public for fixture tests; files without a reliable ayah number are rejected.
  static Map<int, Uri> parseVerseLinks(dynamic json, int surah) {
    final links = <int, Uri>{};
    void walk(dynamic node, [int? contextualSurah]) {
      if (node is List) {
        for (final item in node) { walk(item, contextualSurah); }
        return;
      }
      if (node is! Map) return;
      final declaredSurah = int.tryParse('${node['sura_id'] ?? node['surah'] ?? contextualSurah ?? ''}');
      final rawUrl = node['url'];
      if (rawUrl is String) {
        final uri = Uri.tryParse(rawUrl);
        final parts = uri?.pathSegments ?? const <String>[];
        final filename = parts.isEmpty ? '' : parts.last;
        final match = RegExp(r'^(\d{3})(\d{3})\.mp3$', caseSensitive: false).firstMatch(filename);
        final byFile = match == null ? null : int.tryParse(match.group(2)!);
        final fileSurah = match == null ? null : int.tryParse(match.group(1)!);
        final byField = int.tryParse('${node['ayah'] ?? node['aya'] ?? node['ayah_number'] ?? node['verse_number'] ?? ''}');
        final number = byFile ?? byField;
        if (uri != null && uri.scheme == 'https' && number != null &&
            number >= 1 && number <= quranVerseCounts[surah - 1] &&
            (declaredSurah == null || declaredSurah == surah) &&
            (fileSurah == null || fileSurah == surah)) {
          final old = links[number];
          if (old != null && old != uri) {
            throw const FormatException('Ambiguous ayah audio URLs');
          }
          links[number] = uri;
        }
      }
      for (final entry in node.entries) {
        final key = int.tryParse('${entry.key}');
        walk(entry.value, key != null && key >= 1 && key <= 114
            ? key : declaredSurah);
      }
    }
    walk(json);
    final needed = quranVerseCounts[surah - 1];
    if (links.length != needed ||
        List.generate(needed, (i) => i + 1).any((n) => !links.containsKey(n))) {
      throw const FormatException(
          'MP3Quran did not return a complete per-ayah playlist for this surah');
    }
    return links;
  }
}

class MukhtasarCancelled implements Exception {
  const MukhtasarCancelled();
}
