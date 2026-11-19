import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/audio/mukhtasar_surah_cache.dart';

List<int> _mp3Bytes() => <int>[0x49, 0x44, 0x33, ...List<int>.filled(180000, 0x61)];

void main() {
  late Directory temporaryRoot;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp('qoout_mukhtasar_test_');
  });
  tearDown(() async {
    if (await temporaryRoot.exists()) await temporaryRoot.delete(recursive: true);
  });

  test('downloads once, reopens a local MP3 without contacting the server', () async {
    var requests = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests++;
      request.response.headers.contentType = ContentType('audio', 'mpeg');
      request.response.add(_mp3Bytes());
      await request.response.close();
    });
    final uri = Uri.parse('http://127.0.0.1:${server.port}/001.mp3');
    final progress = <double>[];
    final cache = MukhtasarSurahCache(
      rootDirectory: temporaryRoot,
      sources: (_) => [uri],
    );
    final file = await cache.ensureSurah(
      1,
      onProgress: (bytes, total) {
        if (total != null) progress.add(bytes / total);
      },
      cancelled: () => false,
    );
    expect(await file.exists(), isTrue);
    expect(await file.length(), _mp3Bytes().length);
    expect(progress, contains(1.0));
    expect(requests, 1);
    await server.close(force: true);

    // Simulates a new app session in airplane mode. No HTTP server exists.
    final newSessionCache = MukhtasarSurahCache(
      rootDirectory: temporaryRoot,
      sources: (_) => [uri],
    );
    final offline = await newSessionCache.ensureSurah(
      1,
      onProgress: (_, __) {},
      cancelled: () => false,
    );
    expect(offline.path, file.path);
    expect(requests, 1);
  });

  test('does not cache HTML as MP3 and falls back to backup source', () async {
    var primary = 0;
    var mirror = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path == '/primary') {
        primary++;
        request.response.headers.contentType = ContentType.html;
        request.response.write('<html>Missing MP3</html>');
      } else {
        mirror++;
        request.response.headers.contentType = ContentType('audio', 'mpeg');
        request.response.add(_mp3Bytes());
      }
      await request.response.close();
    });
    final cache = MukhtasarSurahCache(
      rootDirectory: temporaryRoot,
      sources: (_) => [
        Uri.parse('http://127.0.0.1:${server.port}/primary'),
        Uri.parse('http://127.0.0.1:${server.port}/mirror'),
      ],
    );
    final file = await cache.ensureSurah(
      112,
      onProgress: (_, __) {},
      cancelled: () => false,
    );
    expect(await file.length(), _mp3Bytes().length);
    expect(primary, 1);
    expect(mirror, 1);
    expect((await cache.cachedSurah(112))?.path, file.path);
    await server.close(force: true);
  });

  test('failed transfer is not marked complete; later retry can download', () async {
    var success = false;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (success) {
        request.response.add(_mp3Bytes());
      } else {
        request.response.statusCode = HttpStatus.serviceUnavailable;
        request.response.write('Unavailable');
      }
      await request.response.close();
    });
    final cache = MukhtasarSurahCache(
      rootDirectory: temporaryRoot,
      sources: (_) => [Uri.parse('http://127.0.0.1:${server.port}/surah')],
    );
    await expectLater(
      cache.ensureSurah(114, onProgress: (_, __) {}, cancelled: () => false),
      throwsStateError,
    );
    expect(await cache.cachedSurah(114), isNull);
    success = true;
    expect(await cache.ensureSurah(114,
        onProgress: (_, __) {}, cancelled: () => false), isA<File>());
    await server.close(force: true);
  });

  test('cancelled download does not leave a completed local recording', () async {
    var cancel = false;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.add(_mp3Bytes());
      await request.response.close();
    });
    final cache = MukhtasarSurahCache(
      rootDirectory: temporaryRoot,
      sources: (_) => [Uri.parse('http://127.0.0.1:${server.port}/mp3')],
    );
    await expectLater(
      cache.ensureSurah(3,
        onProgress: (bytes, _) {
          if (bytes > 0) cancel = true;
        },
        cancelled: () => cancel,
      ),
      throwsA(isA<MukhtasarDownloadCancelled>()),
    );
    expect(await cache.cachedSurah(3), isNull);
    final folder = Directory('${temporaryRoot.path}${Platform.pathSeparator}mukhtasar'
        '${Platform.pathSeparator}sura_3');
    expect(await File('${folder.path}${Platform.pathSeparator}full_surah.mp3.part').exists(), isFalse);
    await server.close(force: true);
  });

  test('a corrupted completed MP3 is not considered cached', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.add(_mp3Bytes());
      await request.response.close();
    });
    final cache = MukhtasarSurahCache(
      rootDirectory: temporaryRoot,
      sources: (_) => [Uri.parse('http://127.0.0.1:${server.port}/mp3')],
    );
    final file = await cache.ensureSurah(2,
        onProgress: (_, __) {}, cancelled: () => false);
    await file.writeAsBytes([1, 2, 3], flush: true);
    expect(await cache.cachedSurah(2), isNull);
    await server.close(force: true);
  });
}
