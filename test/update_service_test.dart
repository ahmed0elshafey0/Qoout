import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/update_service.dart';

void main() {
  group('QooutUpdateManifest', () {
    final validJson = <String, dynamic>{
      'appName': 'Qoout',
      'latestVersion': '1.4.39',
      'versionCode': 68,
      'apkUrl':
          'https://drive.google.com/file/d/example-apk-id/view?usp=sharing',
      'releaseDate': '2026-11-08',
      'releaseNotes': ['تحسين الأداء', 'إصلاح بعض المشكلات'],
      'forceUpdate': false,
      'apkSha256': List.filled(64, 'a').join(),
    };

    test('rejects missing, empty and malformed integrity hashes', () {
      for (final value in [null, '', 'abc']) {
        expect(
          () =>
              QooutUpdateManifest.fromJson({...validJson, 'apkSha256': value}),
          throwsFormatException,
        );
      }
    });

    test('parses the agreed JSON structure', () {
      final manifest = QooutUpdateManifest.fromJson(validJson);
      expect(manifest.appName, 'Qoout');
      expect(manifest.latestVersion, '1.4.39');
      expect(manifest.versionCode, 68);
      expect(manifest.releaseNotes, hasLength(2));
      expect(manifest.forceUpdate, isFalse);
    });

    test(
      'uses versionCode rather than the version label to detect updates',
      () {
        final manifest = QooutUpdateManifest.fromJson(validJson);
        expect(manifest.isNewerThan(67), isTrue);
        expect(manifest.isNewerThan(68), isFalse);
        expect(manifest.isNewerThan(69), isFalse);
      },
    );

    test('rejects non-HTTPS APK links', () {
      final invalid = {...validJson, 'apkUrl': 'http://example.com/app.apk'};
      expect(
        () => QooutUpdateManifest.fromJson(invalid),
        throwsFormatException,
      );
    });

    test('rejects a non-Qoout manifest', () {
      final invalid = {...validJson, 'appName': 'OtherApp'};
      expect(
        () => QooutUpdateManifest.fromJson(invalid),
        throwsFormatException,
      );
    });

    test(
      'normalizes browser-copied Drive download URLs to a stable file-ID URL',
      () {
        final uri = normalizeQooutDownloadUrl(
          'https://drive.usercontent.google.com/download?id=FILE123&export=download&confirm=t&uuid=session-token',
        );
        expect(
          uri.toString(),
          'https://drive.usercontent.google.com/download?id=FILE123&export=download&confirm=t',
        );
        expect(uri.queryParameters['confirm'], 't');
        expect(uri.queryParameters.containsKey('uuid'), isFalse);
      },
    );

    test('normalizes a Drive share URL while preserving its resource key', () {
      final uri = normalizeQooutDownloadUrl(
        'https://drive.google.com/file/d/FILE456/view?usp=sharing&resourcekey=KEY789',
      );
      expect(uri.queryParameters['id'], 'FILE456');
      expect(uri.queryParameters['resourcekey'], 'KEY789');
      expect(uri.queryParameters['export'], 'download');
      expect(uri.host, 'drive.usercontent.google.com');
      expect(uri.queryParameters['confirm'], 't');
    });
  });
}
