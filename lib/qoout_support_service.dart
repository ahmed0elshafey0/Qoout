import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:package_info_plus/package_info_plus.dart';
import 'qoout_prefs.dart';
import 'device_info_service.dart';

/// Sends Qoout feedback reports through the project's Google Apps Script.
///
/// The endpoint is public by design. Do not place Google account credentials,
/// tokens, or other private secrets in this file or in the APK.
class QooutSupportService {
  QooutSupportService._();

  static const String endpoint =
      'https://script.google.com/macros/s/AKfycbzPkisQq5o2B_ASJQTFW5DgDfoJoqZ9-Ejj4rbzR3afKfKuJQFP0e-WThZ57rYl05Pblw/exec';

  static const String _installationIdKey =
      'qoout_support_installation_id_v1';
  static const int maxImageBytes = 4 * 1024 * 1024;

  /// Sends a report. [imageBytes] is optional and may use any common gallery image format supported by the picker.
  static Future<void> sendReport({
    required String title,
    required String message,
    Uint8List? imageBytes,
    String? imageMimeType,
    String? imageName,
  }) async {
    if (title.trim().isEmpty || message.trim().length < 10) {
      throw const QooutSupportException(
        'اكتب عنوانًا ووصفًا واضحًا للمشكلة.',
      );
    }

    if (imageBytes != null && imageBytes.length > maxImageBytes) {
      throw const QooutSupportException(
        'حجم الصورة أكبر من 4 ميجابايت. اختر صورة أصغر.',
      );
    }

    final packageInfo = await PackageInfo.fromPlatform();
    final installationId = await _getInstallationId();
    final device = await QooutDeviceInfo.read();

    final payload = <String, dynamic>{
      'installationId': installationId,
      'title': title.trim(),
      'message': message.trim(),
      'appVersion': packageInfo.version,
      'versionCode': packageInfo.buildNumber,
      'deviceManufacturer': device.manufacturer,
      'deviceBrand': device.brand,
      'deviceModel': device.model,
      'androidVersion': device.systemVersion,
      'timezoneId': device.timezoneId,
      'timezoneOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
      'locale': Platform.localeName,
      // Honeypot field. Keep it empty for genuine in-app submissions.
      'website': '',
    };

    if (imageBytes != null) {
      final mime = _normalizeImageMimeType(imageMimeType, imageName);
      if (mime == null) {
        throw const QooutSupportException(
          'تعذر تحديد نوع الصورة. اختر صورة بصيغة شائعة مثل JPG أو PNG أو WEBP أو HEIC.',
        );
      }
      payload['imageBase64'] = base64Encode(imageBytes);
      payload['imageMimeType'] = mime;
      payload['imageName'] = imageName ?? 'qoout_report';
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 20)
      ..userAgent = 'Qoout/${packageInfo.version}';

    try {
      final uri = Uri.parse(endpoint);
      final request = await client.postUrl(uri).timeout(
            const Duration(seconds: 25),
          );
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.write(jsonEncode(payload));

      var response = await request.close().timeout(
            const Duration(seconds: 45),
          );

      // Apps Script ContentService commonly responds to POST with a 302
      // redirect to a one-time script.googleusercontent.com URL. The POST
      // has already been processed; fetch that response URL with GET.
      if (response.statusCode == 301 ||
          response.statusCode == 302 ||
          response.statusCode == 303) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null || location.isEmpty) {
          await response.drain<void>();
          throw const QooutSupportException(
            'استقبل الخادم الطلب لكنه لم يُرجع رابط تأكيد. حاول مرة أخرى.',
          );
        }
        final redirectUri = uri.resolve(location);
        await response.drain<void>();
        final redirectRequest = await client.getUrl(redirectUri).timeout(
              const Duration(seconds: 20),
            );
        redirectRequest.followRedirects = true;
        redirectRequest.headers.set(
          HttpHeaders.acceptHeader,
          'application/json',
        );
        response = await redirectRequest.close().timeout(
              const Duration(seconds: 45),
            );
      }

      final responseText = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw QooutSupportException(
          'تعذر إرسال البلاغ (HTTP ${response.statusCode}). تحقق من نشر الخدمة وإتاحتها لأي شخص.',
        );
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(responseText);
      } on FormatException {
        throw const QooutSupportException(
          'الخادم لم يُرجع ردًا مفهومًا. تأكد من نشر أحدث إصدار من Google Apps Script وإتاحة الوصول لأي شخص.',
        );
      }

      if (decoded is Map && decoded['success'] == true) {
        return;
      }

      final serverMessage = decoded is Map
          ? (decoded['message']?.toString() ?? '')
          : '';
      throw QooutSupportException(
        serverMessage.isNotEmpty
            ? serverMessage
            : 'لم يتم تأكيد استلام البلاغ. حاول مرة أخرى.',
      );
    } on QooutSupportException {
      rethrow;
    } on TimeoutException {
      throw const QooutSupportException(
        'انتهت مهلة الاتصال. تحقق من الإنترنت وحاول مرة أخرى.',
      );
    } on SocketException {
      throw const QooutSupportException(
        'تعذر الاتصال بالإنترنت. تحقق من اتصالك وحاول مرة أخرى.',
      );
    } on HttpException {
      throw const QooutSupportException(
        'حدث خطأ أثناء الاتصال بخادم البلاغات. حاول مرة أخرى.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _getInstallationId() async {
    final preferences = await QoootPrefs.instance();
    final saved = preferences.getString(_installationIdKey);
    if (saved != null && saved.length >= 24) return saved;

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final generated = base64Url.encode(bytes).replaceAll('=', '');
    await preferences.setString(_installationIdKey, generated);
    return generated;
  }

  static String? _normalizeImageMimeType(
    String? mimeType,
    String? fileName,
  ) {
    final normalized = (mimeType ?? '').toLowerCase().trim();
    const allowed = <String>{
      'image/jpeg', 'image/jpg', 'image/pjpeg', 'image/png', 'image/webp', 'image/gif', 'image/bmp',
      'image/tiff', 'image/heic', 'image/heif', 'image/avif',
    };
    if (allowed.contains(normalized)) {
      if (normalized == 'image/jpg' || normalized == 'image/pjpeg') return 'image/jpeg';
      return normalized;
    }

    final name = (fileName ?? '').toLowerCase();
    const extensions = <String, String>{
      '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.jpe': 'image/jpeg',
      '.png': 'image/png', '.webp': 'image/webp', '.gif': 'image/gif',
      '.bmp': 'image/bmp', '.dib': 'image/bmp', '.tif': 'image/tiff',
      '.tiff': 'image/tiff', '.heic': 'image/heic', '.heif': 'image/heif',
      '.avif': 'image/avif',
    };
    for (final entry in extensions.entries) {
      if (name.endsWith(entry.key)) return entry.value;
    }
    return null;
  }

}

class QooutSupportException implements Exception {
  const QooutSupportException(this.message);

  final String message;

  @override
  String toString() => message;
}
