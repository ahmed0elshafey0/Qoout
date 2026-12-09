import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'update_config.dart';
import 'qoout_prefs.dart';

class QooutUpdateManifest {
  const QooutUpdateManifest({
    required this.appName,
    required this.latestVersion,
    required this.versionCode,
    required this.apkUrl,
    required this.releaseDate,
    required this.releaseNotes,
    required this.forceUpdate,
    this.apkSha256,
  });

  final String appName;
  final String latestVersion;
  final int versionCode;
  final String apkUrl;
  final String releaseDate;
  final List<String> releaseNotes;
  final bool forceUpdate;
  final String? apkSha256;

  factory QooutUpdateManifest.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException(
          'Missing or invalid "$key" in qoout_update.json.',
        );
      }
      return value.trim();
    }

    final appName = requiredString('appName');
    if (appName.toLowerCase() != 'qoout') {
      throw const FormatException(
        'The update manifest appName must be "Qoout".',
      );
    }

    final versionCodeValue = json['versionCode'];
    final versionCode = versionCodeValue is int
        ? versionCodeValue
        : int.tryParse('$versionCodeValue');
    if (versionCode == null || versionCode < 1) {
      throw const FormatException('versionCode must be a positive integer.');
    }

    final notesValue = json['releaseNotes'];
    if (notesValue is! List) {
      throw const FormatException('releaseNotes must be a JSON array.');
    }
    final notes = notesValue
        .whereType<String>()
        .map((note) => note.trim())
        .where((note) => note.isNotEmpty)
        .toList(growable: false);

    final apkUrl = requiredString('apkUrl');
    final parsedApkUrl = Uri.tryParse(apkUrl);
    if (parsedApkUrl == null || parsedApkUrl.scheme != 'https' || parsedApkUrl.host.isEmpty) {
      throw const FormatException('apkUrl must be a valid HTTPS URL.');
    }

    final hash = json['apkSha256'];
    final hashValue = hash is String && hash.trim().isNotEmpty
        ? hash.trim().toLowerCase()
        : null;
    if (hashValue == null || !RegExp(r'^[a-f0-9]{64}$').hasMatch(hashValue)) {
      throw const FormatException(
        'apkSha256 must contain 64 hexadecimal characters.',
      );
    }

    return QooutUpdateManifest(
      appName: appName,
      latestVersion: requiredString('latestVersion'),
      versionCode: versionCode,
      apkUrl: apkUrl,
      releaseDate: requiredString('releaseDate'),
      releaseNotes: notes,
      forceUpdate: json['forceUpdate'] == true,
      apkSha256: hashValue,
    );
  }

  bool isNewerThan(int installedVersionCode) =>
      versionCode > installedVersionCode;
}

class QooutUpdateCheck {
  const QooutUpdateCheck({
    required this.installedVersion,
    required this.installedVersionCode,
    required this.manifest,
  });

  final String installedVersion;
  final int installedVersionCode;
  final QooutUpdateManifest manifest;

  bool get hasUpdate => manifest.isNewerThan(installedVersionCode);
}

class QooutDownloadedApk {
  const QooutDownloadedApk({
    required this.filePath,
    required this.bytes,
    required this.sha256,
  });

  final String filePath;
  final int bytes;
  final String sha256;
}

class QooutBackgroundDownloadSnapshot {
  const QooutBackgroundDownloadSnapshot({
    required this.status,
    required this.receivedBytes,
    required this.totalBytes,
    required this.downloadId,
    this.reason,
    this.downloadedApk,
  });

  final String status;
  final int receivedBytes;
  final int totalBytes;
  final int downloadId;
  final int? reason;
  final QooutDownloadedApk? downloadedApk;

  bool get isActive =>
      const {'PENDING', 'RUNNING', 'PAUSED', 'USER_PAUSED'}.contains(status);
  bool get isSuccessful => status == 'SUCCESSFUL' && downloadedApk != null;
  bool get isFailed => status == 'FAILED' || status == 'NOT_FOUND';
}

/// Turns Google Drive share/browser-download links into a stable file-ID URL.
/// Transient `confirm` and `uuid` query parameters are intentionally discarded.
Uri normalizeQooutDownloadUrl(String raw) {
  final uri = Uri.parse(raw.trim());
  if (uri.scheme != 'https') {
    throw const FormatException('Only HTTPS download links are supported.');
  }

  final host = uri.host.toLowerCase();
  final isDriveHost =
      host == 'drive.google.com' ||
      host == 'www.drive.google.com' ||
      host == 'drive.usercontent.google.com';
  if (!isDriveHost) return uri;

  String? fileId = uri.queryParameters['id'];
  final pathMatch = RegExp(r'/file/d/([^/]+)').firstMatch(uri.path);
  fileId ??= pathMatch?.group(1);
  if (fileId == null || fileId.isEmpty) return uri;

  final parameters = <String, String>{
    'id': fileId,
    'export': 'download',
    // Google Drive may show a virus-scan confirmation for larger APKs.
    // Keep the stable confirmation flag, but never reuse the per-download UUID.
    'confirm': 't',
  };
  final resourceKey = uri.queryParameters['resourcekey'];
  if (resourceKey != null && resourceKey.isNotEmpty) {
    parameters['resourcekey'] = resourceKey;
  }
  return Uri.https('drive.usercontent.google.com', '/download', parameters);
}

class QooutUpdateService {
  QooutUpdateService({String? manifestUrl})
    : manifestUrl = (manifestUrl ?? qooutUpdateManifestUrl).trim();

  final String manifestUrl;
  static const MethodChannel _channel = MethodChannel('com.qoout/app_update');
  static const int _maxManifestBytes = 512 * 1024;
  static const int _maxApkBytes = 400 * 1024 * 1024;
  static const String _pendingPathKey = 'qoout_update_pending_apk_path';
  static const String _pendingVersionKey = 'qoout_update_pending_version_code';
  static const String _pendingStartedAtKey = 'qoout_update_pending_started_at';
  static const String _backgroundDownloadIdKey =
      'qoout_update_download_manager_id';
  static const String _backgroundVersionKey =
      'qoout_update_download_version_code';
  static const String _backgroundPathKey = 'qoout_update_download_file_path';
  static const String _autoDownloadKey = 'qoout_auto_download_updates';
  static final Map<int, Future<QooutBackgroundDownloadSnapshot>>
  _inFlightDownloads = {};

  bool get isConfigured =>
      manifestUrl.isNotEmpty && !manifestUrl.contains('REPLACE_WITH_');

  Future<QooutUpdateCheck> checkForUpdate() async {
    if (!isConfigured) {
      throw StateError(
        'أضف رابط المشاركة العام لملف qoout_update.json داخل lib/update_config.dart أولاً.',
      );
    }

    final bytes = await _getBytes(
      normalizeQooutDownloadUrl(manifestUrl),
      _maxManifestBytes,
    );
    final decoded = utf8.decode(bytes, allowMalformed: false);
    final dynamic value = jsonDecode(decoded);
    if (value is! Map<String, dynamic>) {
      throw const FormatException(
        'qoout_update.json must contain a JSON object.',
      );
    }
    final manifest = QooutUpdateManifest.fromJson(value);
    final packageInfo = await PackageInfo.fromPlatform();
    final installedCode = int.tryParse(packageInfo.buildNumber) ?? 0;
    return QooutUpdateCheck(
      installedVersion: packageInfo.version,
      installedVersionCode: installedCode,
      manifest: manifest,
    );
  }

  Future<Uint8List> _getBytes(Uri uri, int maxBytes) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.userAgentHeader, 'Qoout-Updater/1.0');
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json, application/octet-stream, */*',
      );
      // Drive file IDs remain stable across Manage versions uploads; bypass stale manifest caches.
      request.headers.set('Cache-Control', 'no-cache, no-store, max-age=0');
      request.headers.set('Pragma', 'no-cache');
      final response = await request.close().timeout(
        const Duration(seconds: 45),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'HTTP ${response.statusCode} while reading the update manifest.',
          uri: uri,
        );
      }
      final builder = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        received += chunk.length;
        if (received > maxBytes) {
          throw const FormatException(
            'The update manifest is unexpectedly large.',
          );
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> getAutoDownloadEnabled() async {
    final prefs = await QoootPrefs.instance();
    return prefs.getBool(_autoDownloadKey) ?? false;
  }

  static Future<void> setAutoDownloadEnabled(bool enabled) async {
    final prefs = await QoootPrefs.instance();
    await prefs.setBool(_autoDownloadKey, enabled);
  }

  /// Enqueues the APK with Android DownloadManager. The system service owns the
  /// transfer, so it continues when this page/activity is closed or the process
  /// is reclaimed. Re-entering the page reattaches to the saved DownloadManager ID.
  Future<QooutBackgroundDownloadSnapshot> startBackgroundApkDownload(
    QooutUpdateManifest manifest,
  ) {
    final existing = _inFlightDownloads[manifest.versionCode];
    if (existing != null) return existing;

    late final Future<QooutBackgroundDownloadSnapshot> operation;
    operation = _startBackgroundApkDownload(manifest).whenComplete(() {
      _inFlightDownloads.remove(manifest.versionCode);
    });
    _inFlightDownloads[manifest.versionCode] = operation;
    return operation;
  }

  Future<QooutBackgroundDownloadSnapshot> _startBackgroundApkDownload(
    QooutUpdateManifest manifest,
  ) async {
    if (manifest.apkSha256 == null) {
      throw const FormatException('Missing APK integrity hash.');
    }
    final prefs = await QoootPrefs.instance();
    await prefs.reload();
    final oldId = prefs.getInt(_backgroundDownloadIdKey);
    final oldVersion = prefs.getInt(_backgroundVersionKey);

    if (oldId != null && oldVersion == manifest.versionCode) {
      try {
        final existing = await getBackgroundDownloadSnapshot(
          manifest: manifest,
        );
        if (existing != null && !existing.isFailed) return existing;
      } catch (error) {
        debugPrint('Qoout updater discarded an invalid cached APK: $error');
        await clearBackgroundDownload(
          deleteFile: true,
          removeSystemRecord: true,
        );
      }
    }

    if (oldId != null) {
      try {
        if (oldId == -84) {
          await controlDownload('cancel');
        } else {
          await _channel.invokeMethod<int>('removeBackgroundApkDownload', {
            'downloadId': oldId,
          });
        }
      } catch (_) {}
    }
    final oldPath = prefs.getString(_backgroundPathKey);
    if (oldPath != null && oldPath.isNotEmpty) {
      try {
        final oldFile = File(oldPath);
        if (await oldFile.exists()) await oldFile.delete();
      } catch (_) {}
    }

    await prefs.setString('qoout_download_expected_sha256', manifest.apkSha256!);
    final response = await _channel.invokeMapMethod<String, dynamic>(
      'controlledUpdate',
      {
        'action': 'start',
        'url': normalizeQooutDownloadUrl(manifest.apkUrl).toString(),
        'fileName': 'Qoout_${manifest.versionCode}.apk',
        'title': 'تحديث قُوت ${manifest.latestVersion}',
        'description': 'يستمر تنزيل التحديث في الخلفية حتى عند مغادرة التطبيق.',
      },
    );
    if (response == null) {
      throw StateError('Android did not start the background download.');
    }
    final downloadId = (response['downloadId'] as num?)?.toInt();
    final filePath = response['filePath'] as String?;
    if (downloadId == null || filePath == null || filePath.isEmpty) {
      throw StateError(
        'Android returned incomplete background-download information.',
      );
    }

    await prefs.setInt(_backgroundDownloadIdKey, downloadId);
    await prefs.setInt(_backgroundVersionKey, manifest.versionCode);
    await prefs.setString(_backgroundPathKey, filePath);
    await prefs.setString(
      'qoout_download_expected_sha256',
      manifest.apkSha256!,
    );
    return QooutBackgroundDownloadSnapshot(
      status: 'PENDING',
      receivedBytes: 0,
      totalBytes: 0,
      downloadId: downloadId,
    );
  }

  Future<QooutBackgroundDownloadSnapshot?> getBackgroundDownloadSnapshot({
    QooutUpdateManifest? manifest,
  }) async {
    final prefs = await QoootPrefs.instance();
    await prefs.reload();
    final downloadId = prefs.getInt(_backgroundDownloadIdKey);
    final versionCode = prefs.getInt(_backgroundVersionKey);
    final filePath = prefs.getString(_backgroundPathKey);
    if (downloadId == null ||
        versionCode == null ||
        filePath == null ||
        filePath.isEmpty) {
      return null;
    }
    if (manifest != null && manifest.versionCode != versionCode) return null;

    final raw = await _channel.invokeMapMethod<String, dynamic>(
      downloadId == -84
          ? 'controlledUpdateSnapshot'
          : 'queryBackgroundApkDownload',
      {'downloadId': downloadId, 'versionCode': versionCode},
    );
    final nativePath = raw?['filePath'] as String?;
    if (nativePath != null && nativePath.isNotEmpty && nativePath != filePath) {
      await prefs.setString(_backgroundPathKey, nativePath);
    }
    final resolvedFilePath = nativePath?.isNotEmpty == true
        ? nativePath!
        : filePath;
    final status = raw?['status'] as String? ?? 'NOT_FOUND';
    final received = (raw?['bytesDownloaded'] as num?)?.toInt() ?? 0;
    final total = (raw?['totalBytes'] as num?)?.toInt() ?? 0;
    final reason = (raw?['reason'] as num?)?.toInt();

    if (status == 'SUCCESSFUL' || status == 'NOT_FOUND') {
      final expectedHash =
          manifest?.apkSha256 ??
          prefs.getString('qoout_download_expected_sha256');
      if (expectedHash == null) {
        throw const FormatException(
          'تعذر التحقق من التحديث: بيانات البصمة غير متاحة. أعد فحص التحديثات.',
        );
      }
      final file = File(resolvedFilePath);
      if (await file.exists() && await file.length() >= 4) {
        final apk = await _validateApkFile(file, expectedSha256: expectedHash);
        return QooutBackgroundDownloadSnapshot(
          status: 'SUCCESSFUL',
          receivedBytes: apk.bytes,
          totalBytes: apk.bytes,
          downloadId: downloadId,
          reason: reason,
          downloadedApk: apk,
        );
      }
      if (status == 'SUCCESSFUL') {
        return QooutBackgroundDownloadSnapshot(
          status: 'FAILED',
          receivedBytes: received,
          totalBytes: total,
          downloadId: downloadId,
          reason: reason,
        );
      }
    }

    return QooutBackgroundDownloadSnapshot(
      status: status,
      receivedBytes: received,
      totalBytes: total,
      downloadId: downloadId,
      reason: reason,
    );
  }

  Future<QooutDownloadedApk> _validateApkFile(
    File file, {
    String? expectedSha256,
  }) async {
    if (expectedSha256 == null ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedSha256)) {
      throw const FormatException('Missing APK integrity hash.');
    }
    final bytes = await file.length();
    if (bytes < 4 || bytes > _maxApkBytes) {
      throw const FormatException('The downloaded APK size is invalid.');
    }
    final magic = await file
        .openRead(0, 4)
        .expand((chunk) => chunk)
        .take(4)
        .toList();
    if (magic.length != 4 ||
        magic[0] != 0x50 ||
        magic[1] != 0x4B ||
        !(magic[2] == 0x03 || magic[2] == 0x05 || magic[2] == 0x07)) {
      throw const FormatException(
        'الرابط لم يُرجع ملف APK صالحاً. قد يكون Google Drive أعاد صفحة تأكيد HTML بدلاً من الملف.',
      );
    }
    final digest = await sha256.bind(file.openRead()).first;
    final digestText = digest.toString().toLowerCase();
    if (digestText != expectedSha256) {
      throw const FormatException(
        'فشل التحقق من بصمة SHA-256 للملف؛ تم إلغاء التثبيت لحماية جهازك.',
      );
    }
    return QooutDownloadedApk(
      filePath: file.path,
      bytes: bytes,
      sha256: digestText,
    );
  }

  Future<void> controlDownload(String action) async {
    final prefs = await QoootPrefs.instance();
    final id = prefs.getInt(_backgroundDownloadIdKey);
    if (id != null && id != -84 && action == 'cancel') {
      await _channel.invokeMethod<int>('removeBackgroundApkDownload', {'downloadId': id});
      return;
    }
    if (id != -84 && action != 'cancel') {
      throw StateError(
        'يتولى النظام هذا التنزيل في الخلفية. يمكنك إلغاؤه وبدء تنزيل يدوي للتحكم في الإيقاف المؤقت.',
      );
    }
    await _channel.invokeMethod('controlledUpdate', {'action': action});
  }

  Future<void> clearBackgroundDownload({
    bool deleteFile = true,
    bool removeSystemRecord = true,
  }) async {
    final prefs = await QoootPrefs.instance();
    final id = prefs.getInt(_backgroundDownloadIdKey);
    final path = prefs.getString(_backgroundPathKey);
    if (removeSystemRecord && id != null) {
      try {
        if (id == -84) {
          await controlDownload('cancel');
        } else {
          await _channel.invokeMethod<int>('removeBackgroundApkDownload', {
            'downloadId': id,
          });
        }
      } catch (error) {
        debugPrint(
          'Qoout updater could not remove DownloadManager record: $error',
        );
      }
    }
    if (deleteFile && path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (error) {
        debugPrint('Qoout updater could not remove downloaded APK: $error');
      }
    }
    await prefs.remove(_backgroundDownloadIdKey);
    await prefs.remove(_backgroundVersionKey);
    await prefs.remove(_backgroundPathKey);
    await prefs.remove('qoout_download_expected_sha256');
  }

  /// Runs on app startup only when the user enabled automatic downloading.
  /// The download itself is delegated to Android DownloadManager.
  static Future<void> autoCheckAndDownloadIfEnabled() async {
    if (!Platform.isAndroid) return;
    try {
      // If the installer completed while Qoout was backgrounded, reconcile the
      // installed version and remove the temporary APK now. If installation was
      // cancelled, this method clears only the pending-installer marker and keeps
      // the verified APK available for another attempt.
      await cleanupAfterInstallerReturn();
      if (!await getAutoDownloadEnabled()) return;
      final service = QooutUpdateService();
      final check = await service.checkForUpdate();
      if (check.hasUpdate &&
          (await QoootPrefs.instance()).getInt(
                'qoout_cancelled_update_version',
              ) !=
              check.manifest.versionCode) {
        await service.startBackgroundApkDownload(check.manifest);
      }
    } catch (error) {
      debugPrint('Qoout automatic update check/download skipped: $error');
    }
  }

  Future<bool> canInstallUnknownApps() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
  }

  Future<void> openUnknownAppsSettings() async {
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  Future<void> launchInstaller(
    QooutDownloadedApk apk,
    int targetVersionCode,
  ) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('APK installation is supported on Android only.');
    }
    await markInstallerPending(apk.filePath, targetVersionCode);
    try {
      final launched = await _channel.invokeMethod<bool>('installApk', {
        'filePath': apk.filePath,
        'versionCode': targetVersionCode,
      });
      if (launched != true) {
        await clearPendingInstaller(deleteFile: false);
        throw StateError('Android did not launch the package installer.');
      }
    } on PlatformException {
      await clearPendingInstaller(deleteFile: false);
      rethrow;
    } catch (_) {
      await clearPendingInstaller(deleteFile: false);
      rethrow;
    }
  }

  static Future<void> markInstallerPending(
    String path,
    int targetVersionCode,
  ) async {
    final prefs = await QoootPrefs.instance();
    await prefs.setString(_pendingPathKey, path);
    await prefs.setInt(_pendingVersionKey, targetVersionCode);
    await prefs.setInt(
      _pendingStartedAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<void> clearPendingInstaller({bool deleteFile = true}) async {
    final prefs = await QoootPrefs.instance();
    final path = prefs.getString(_pendingPathKey);
    if (deleteFile && path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (error) {
        debugPrint('Qoout updater could not remove temporary APK: $error');
      }
    }
    await prefs.remove(_pendingPathKey);
    await prefs.remove(_pendingVersionKey);
    await prefs.remove(_pendingStartedAtKey);
  }

  /// Called after Android returns from the package installer, or on next launch.
  /// Installer success is determined from the real installed versionCode.
  static Future<bool> cleanupAfterInstallerReturn() async {
    final prefs = await QoootPrefs.instance();
    final path = prefs.getString(_pendingPathKey);
    if (path == null || path.isEmpty) return false;

    final targetCode = prefs.getInt(_pendingVersionKey) ?? 0;
    final packageInfo = await PackageInfo.fromPlatform();
    final installedCode = int.tryParse(packageInfo.buildNumber) ?? 0;
    final updated = installedCode >= targetCode && targetCode > 0;

    // Keep the verified APK after a cancelled installer so the user can retry.
    await clearPendingInstaller(deleteFile: updated);
    if (updated) {
      await QooutUpdateService().clearBackgroundDownload(
        deleteFile: true,
        removeSystemRecord: true,
      );
    }
    return updated;
  }
}
