import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'mukhtasar_surah_audio.dart';

/// Persists each full-surah Mukhtasar MP3 in the app support directory.
///
/// Files are never considered downloaded until the entire response has been
/// received, verified, and a completion manifest has been committed. Playback
/// checks local storage *before* any network operation, including offline.
class MukhtasarSurahCache {
  MukhtasarSurahCache({
    Directory? rootDirectory,
    List<Uri> Function(int surah)? sources,
  })  : _rootDirectory = rootDirectory,
        _sources = sources ?? MukhtasarSurahAudio.sources;

  static final instance = MukhtasarSurahCache();

  final Directory? _rootDirectory;
  final List<Uri> Function(int surah) _sources;

  static const String _audioName = 'full_surah.mp3';
  static const String _manifestName = 'full_surah_complete.json';
  static const int _minimumMp3Bytes = 4096;

  static void _validateSurah(int surah) {
    if (surah < 1 || surah > 114) {
      throw RangeError.range(surah, 1, 114, 'surah');
    }
  }

  Future<Directory> _surahDirectory(int surah) async {
    final root = _rootDirectory ?? await getApplicationSupportDirectory();
    return Directory('${root.path}${Platform.pathSeparator}mukhtasar'
        '${Platform.pathSeparator}sura_$surah');
  }

  /// A complete local surah can be returned without Wi-Fi, API calls, or HEAD
  /// requests. The file size is compared against the atomically saved receipt.
  Future<File?> cachedSurah(int surah) async {
    _validateSurah(surah);
    final folder = await _surahDirectory(surah);
    final audio = File('${folder.path}${Platform.pathSeparator}$_audioName');
    final manifest =
        File('${folder.path}${Platform.pathSeparator}$_manifestName');
    if (!await audio.exists() || !await manifest.exists()) return null;
    try {
      final receipt = jsonDecode(await manifest.readAsString());
      if (receipt is! Map || receipt['format'] != 1 ||
          receipt['surah'] != surah ||
          receipt['bytes'] is! int ||
          receipt['bytes'] < _minimumMp3Bytes ||
          await audio.length() != receipt['bytes']) {
        return null;
      }
      final signature = await audio.openRead(0, 3).first;
      if (!_isMp3(signature)) return null;
      return audio;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Download on first use, play locally forever after. An aborted download
  /// leaves no 'complete' receipt. Try the official recording first, then the
  /// mirror, and never cache an HTML error page as MP3.
  Future<File> ensureSurah(
    int surah, {
    required void Function(int bytes, int? total) onProgress,
    required bool Function() cancelled,
  }) async {
    _validateSurah(surah);
    final cached = await cachedSurah(surah);
    if (cached != null) return cached;
    _throwIfCancelled(cancelled);

    final folder = await _surahDirectory(surah);
    await folder.create(recursive: true);
    final audio = File('${folder.path}${Platform.pathSeparator}$_audioName');
    final partial = File('${audio.path}.part');
    final manifest =
        File('${folder.path}${Platform.pathSeparator}$_manifestName');
    final receiptTemp = File('${manifest.path}.part');

    // Incomplete files from a previous killed process are never playable.
    await _deleteIfExists(manifest);
    await _deleteIfExists(receiptTemp);
    await _deleteIfExists(partial);
    Object? lastError;
    for (final source in _sources(surah)) {
      _throwIfCancelled(cancelled);
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 25);
      try {
        final request = await client.getUrl(source)
            .timeout(const Duration(seconds: 30));
        final response = await request.close()
            .timeout(const Duration(seconds: 40));
        _throwIfCancelled(cancelled);
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('HTTP ${response.statusCode}', uri: source);
        }

        final expected = response.contentLength;
        final total = expected > 0 ? expected : null;
        var received = 0;
        var lastReported = 0;
        final prefix = <int>[];
        final sink = partial.openWrite();
        try {
          onProgress(0, total);
          await for (final chunk in response.timeout(const Duration(seconds: 40))) {
            _throwIfCancelled(cancelled);
            received += chunk.length;
            if (prefix.length < 3) {
              prefix.addAll(chunk.take(3 - prefix.length));
            }
            sink.add(chunk);
            // Avoid repainting the player bar for every network packet.
            if (received - lastReported >= 128 * 1024) {
              lastReported = received;
              onProgress(received, total);
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        _throwIfCancelled(cancelled);
        if (received < _minimumMp3Bytes ||
            (total != null && received != total) ||
            !_isMp3(prefix)) {
          throw const FormatException('Incomplete or invalid Mukhtasar MP3');
        }
        // A previous uncommitted audio file must never masquerade as complete.
        await _deleteIfExists(audio);
        await partial.rename(audio.path);
        await receiptTemp.writeAsString(jsonEncode({
          'format': 1,
          'surah': surah,
          'bytes': received,
        }), flush: true);
        await receiptTemp.rename(manifest.path);
        final result = await cachedSurah(surah);
        if (result == null) {
          throw const FileSystemException('Could not verify cached MP3');
        }
        onProgress(received, received);
        return result;
      } on MukhtasarDownloadCancelled {
        await _deleteIfExists(partial);
        await _deleteIfExists(receiptTemp);
        rethrow;
      } catch (error) {
        lastError = error;
        await _deleteIfExists(partial);
        await _deleteIfExists(receiptTemp);
      } finally {
        client.close(force: true);
      }
    }
    throw StateError('All Mukhtasar audio downloads failed: $lastError');
  }

  static bool _isMp3(List<int> prefix) => prefix.length >= 3 &&
      ((prefix[0] == 0x49 && prefix[1] == 0x44 && prefix[2] == 0x33) ||
          (prefix[0] == 0xFF && (prefix[1] & 0xE0) == 0xE0));

  static void _throwIfCancelled(bool Function() cancelled) {
    if (cancelled()) throw const MukhtasarDownloadCancelled();
  }

  static Future<void> _deleteIfExists(File file) async {
    if (await file.exists()) await file.delete();
  }
}

class MukhtasarDownloadCancelled implements Exception {
  const MukhtasarDownloadCancelled();
}
