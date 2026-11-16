import 'app_palette.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_localizations.dart';
import 'update_config.dart';
import 'update_service.dart';
import 'qoout_prefs.dart';

class UpdateCenterPage extends StatefulWidget {
  const UpdateCenterPage({super.key, this.autoCheck = true});
  final bool autoCheck;

  @override
  State<UpdateCenterPage> createState() => _UpdateCenterPageState();
}

class _UpdateCenterPageState extends State<UpdateCenterPage> with WidgetsBindingObserver {
  final QooutUpdateService _service = QooutUpdateService();
  PackageInfo? _packageInfo;
  QooutUpdateCheck? _check;
  QooutDownloadedApk? _downloaded;
  String? _error;
  bool _checking = false;
  bool _downloading = false;
  bool _installing = false;
  bool _canInstall = false;
  int _received = 0;
  int _total = 0;
  bool _returnedFromInstaller = false;
  bool _autoDownloadEnabled = false;
  String _downloadStatus = '';
  double _speed = 0;
  int? _sampleBytes;
  DateTime? _sampleTime;
  bool _controlBusy = false;
  bool _pollBusy = false;
  int _transferEpoch = 0;
  Timer? _downloadPollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializePage());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _downloadPollTimer?.cancel();
    _downloadPollTimer = null;
    super.dispose();
  }

  Future<void> _initializePage() async {
    final prefs = await QoootPrefs.instance();
    final autoDownload = prefs.getBool('qoout_auto_download_updates') ?? false;
    if (mounted) setState(() => _autoDownloadEnabled = autoDownload);
    await _loadCurrentPackage();
    await _refreshInstallPermission();
    if (widget.autoCheck && _service.isConfigured) {
      await _checkForUpdates();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_returnedFromInstaller) {
        _returnedFromInstaller = false;
        unawaited(_handleInstallerReturn());
      } else {
        unawaited(_refreshInstallPermission());
      }
    }
  }

  Future<void> _handleInstallerReturn() async {
    final updated = await QooutUpdateService.cleanupAfterInstallerReturn();
    await _loadCurrentPackage();
    await _refreshInstallPermission();
    if (!mounted) return;
    if (updated) {
      setState(() {
        _downloaded = null;
        _downloading = false;
        _downloadStatus = '';
      });
      _downloadPollTimer?.cancel();
      _downloadPollTimer = null;
    } else {
      final manifest = _check?.manifest;
      if (manifest != null) await _restoreBackgroundDownload(manifest);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(updated
          ? tr('تم تثبيت التحديث بنجاح. شكرًا لاستخدام قُوت.', 'The update was installed successfully. Thank you for using Qoout.')
          : tr('لم يكتمل تثبيت التحديث. احتفظنا بالملف لتتمكن من إعادة المحاولة.', 'The update was not installed. The downloaded file has been kept so you can retry.')),
    ));
    if (updated) unawaited(_checkForUpdates());
  }

  Future<void> _loadCurrentPackage() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _packageInfo = info);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _refreshInstallPermission() async {
    if (!Platform.isAndroid) return;
    try {
      final allowed = await _service.canInstallUnknownApps();
      if (mounted) setState(() => _canInstall = allowed);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    }
  }

  Future<void> _checkForUpdates() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final result = await _service.checkForUpdate();
      if (!mounted) return;
      setState(() => _check = result);
      if (result.hasUpdate) {
        await _restoreBackgroundDownload(result.manifest);
        if (_autoDownloadEnabled && _downloaded == null && !_downloading &&
            (await QoootPrefs.instance()).getInt('qoout_cancelled_update_version') != result.manifest.versionCode) {
          await _startBackgroundDownload(result.manifest, automatic: true);
        }
      } else {
        _downloadPollTimer?.cancel();
        _downloadPollTimer = null;
        if (mounted) setState(() {
          _downloaded = null;
          _downloading = false;
          _downloadStatus = '';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _restoreBackgroundDownload(QooutUpdateManifest manifest) async {
    try {
      final snapshot = await _service.getBackgroundDownloadSnapshot(manifest: manifest);
      if (!mounted) return;
      if (snapshot == null) {
        setState(() {
          _downloaded = null;
          _downloading = false;
          _downloadStatus = '';
        });
        return;
      }
      _applyDownloadSnapshot(snapshot);
      if (snapshot.isActive) _startDownloadPolling();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _downloading = false;
      });
    }
  }

  void _applyDownloadSnapshot(QooutBackgroundDownloadSnapshot snapshot) {
    if (!mounted) return;
    final now = DateTime.now();
    final elapsed = _sampleTime == null ? 0 : now.difference(_sampleTime!).inMilliseconds;
    final delta = snapshot.receivedBytes - (_sampleBytes ?? snapshot.receivedBytes);
    _speed = snapshot.status == 'RUNNING' && elapsed > 0 && delta >= 0 ? delta * 1000 / elapsed : 0;
    _sampleBytes = snapshot.receivedBytes; _sampleTime = now;
    setState(() {
      _received = snapshot.receivedBytes;
      _total = snapshot.totalBytes;
      _downloadStatus = snapshot.status;
      _downloading = snapshot.isActive;
      if (snapshot.downloadedApk != null) {
        _downloaded = snapshot.downloadedApk;
        _downloading = false;
      }
    });
    if (!snapshot.isActive) {
      _downloadPollTimer?.cancel();
      _downloadPollTimer = null;
    }
  }

  void _startDownloadPolling() {
    _downloadPollTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_pollBackgroundDownload()),
    );
  }

  Future<void> _pollBackgroundDownload() async {
    final manifest = _check?.manifest;
    if (manifest == null || _pollBusy || _controlBusy) return;
    _pollBusy = true;
    final epoch = _transferEpoch;
    try {
      final snapshot = await _service.getBackgroundDownloadSnapshot(manifest: manifest);
      if (!mounted || epoch != _transferEpoch) return;
      if (snapshot == null) {
        _downloadPollTimer?.cancel();
        _downloadPollTimer = null;
        setState(() => _downloading = false);
        return;
      }
      _applyDownloadSnapshot(snapshot);
      if (snapshot.isSuccessful) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('اكتمل تنزيل التحديث والتحقق من سلامته.', 'Update downloaded and verified.')),
        ));
      } else if (snapshot.isFailed) {
        setState(() {
          _downloading = false;
          _error = tr(
            'تعذر إكمال التنزيل في الخلفية. رمز Android: ${snapshot.reason ?? 0}',
            'Background download failed. Android reason: ${snapshot.reason ?? 0}',
          );
        });
      }
    } catch (error) {
      if (!mounted || epoch != _transferEpoch) return;
      _downloadPollTimer?.cancel();
      _downloadPollTimer = null;
      setState(() {
        _downloading = false;
        _error = _friendlyError(error);
      });
    } finally { _pollBusy = false; }
  }

  Future<void> _startBackgroundDownload(
    QooutUpdateManifest manifest, {
    bool automatic = false,
  }) async {
    if (_downloading || _downloaded != null) return;
    if (!Platform.isAndroid) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('تنزيل وتثبيت ملفات APK متاح على Android فقط.', 'APK downloads and installation are available on Android only.')),
        ));
      }
      return;
    }
    if (mounted) setState(() {
      _downloading = true;
      _received = 0;
      _total = 0;
      _downloadStatus = 'PENDING';
      _error = null;
    });
    try {
      final snapshot = await _service.startBackgroundApkDownload(manifest);
      if (!mounted) return;
      _applyDownloadSnapshot(snapshot);
      if (snapshot.downloadedApk != null) return;
      _startDownloadPolling();
      if (!automatic) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('بدأ تنزيل التحديث وسيستمر حتى عند مغادرة هذه الصفحة.', 'The update download has started and will continue if you leave this page.')),
        ));
      }
    } catch (error) {
      if (mounted) setState(() {
        _downloading = false;
        _downloadStatus = '';
        _error = _friendlyError(error);
      });
    }
  }

  Future<void> _setAutoDownload(bool enabled) async {
    setState(() => _autoDownloadEnabled = enabled);
    await QooutUpdateService.setAutoDownloadEnabled(enabled);
    final manifest = _check?.manifest;
    if (enabled && manifest != null && (_check?.hasUpdate ?? false) &&
        _downloaded == null && !_downloading) {
      await _startBackgroundDownload(manifest, automatic: true);
    }
    if (!enabled && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('تم إيقاف التنزيل التلقائي. أي تنزيل بدأ بالفعل سيستمر حتى يكتمل.', 'Automatic downloading is off. Any download already in progress will continue.')),
      ));
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
    return message;
  }

  Future<void> _openInstallPermission() async {
    try {
      await _service.openUnknownAppsSettings();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    }
  }

  Future<void> _downloadUpdate() async {
    final manifest = _check?.manifest;
    if (manifest == null || !(_check?.hasUpdate ?? false) || _downloading) return;
    await _startBackgroundDownload(manifest);
  }

  Future<void> _installDownloaded() async {
    final apk = _downloaded;
    final check = _check;
    if (apk == null || check == null || _installing) return;
    setState(() { _installing = true; _error = null; });
    try {
      final allowed = await _service.canInstallUnknownApps();
      if (!allowed) {
        await _openInstallPermission();
        return;
      }
      await _service.launchInstaller(apk, check.manifest.versionCode);
      _returnedFromInstaller = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('وافق على تثبيت التحديث من شاشة Android التي ظهرت.', 'Confirm the update in the Android installer.')),
      ));
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _control(String action) async {
    if (_controlBusy) return;
    _transferEpoch++;
    setState(() => _controlBusy = true);
    try {
      await _service.controlDownload(action);
      if (action == 'cancel') {
        final prefs = await QoootPrefs.instance();
        await prefs.setInt('qoout_cancelled_update_version', _check!.manifest.versionCode);
        await _service.clearBackgroundDownload();
        _downloadPollTimer?.cancel(); _downloadPollTimer = null;
        if (mounted) setState(() { _downloading = false; _downloaded = null; _received = 0; _total = 0; _speed = 0; _downloadStatus = ''; });
      } else { await Future<void>.delayed(const Duration(milliseconds: 150)); await _restoreBackgroundDownload(_check!.manifest); }
    } catch (error) { if (mounted) setState(() => _error = _friendlyError(error)); }
    finally { if (mounted) setState(() => _controlBusy = false); }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final check = _check;
    final manifest = check?.manifest;
    final hasUpdate = check?.hasUpdate ?? false;
    final double? progress = _total > 0 ? (_received / _total).clamp(0.0, 1.0).toDouble() : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('تحديثات التطبيق', 'App updates')),
        actions: [
          IconButton(
            tooltip: tr('التحقق من التحديثات', 'Check for updates'),
            onPressed: _checking || !_service.isConfigured ? null : _checkForUpdates,
            icon: _checking
                ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [appPalette.tone(Color(0xFF166A46)), appPalette.tone(Color(0xFF3E5646))],
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(17)),
                child: const Icon(Icons.system_update_alt_rounded, color: Color(0xFFE7D3AD), size: 30),
              ),
              const SizedBox(width: 15),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('مركز تحديثات قُوت', 'Qoout Update Center'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(tr('احصل على أحدث التحسينات والإصلاحات.', 'Get the latest improvements and fixes.'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ])),
            ]),
          ),
          const SizedBox(height: 16),
          _infoCard(context, title: tr('الإصدار المثبّت', 'Installed version'), value: _packageInfo == null ? '—' : '${_packageInfo!.version} (${_packageInfo!.buildNumber})', icon: Icons.phone_android_rounded),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.outlineVariant.withValues(alpha: .55)),
            ),
            child: SwitchListTile.adaptive(
              value: _autoDownloadEnabled,
              onChanged: _setAutoDownload,
              secondary: Icon(Icons.download_for_offline_rounded, color: appPalette.icon),
              title: Text(tr('تنزيل التحديثات تلقائياً', 'Download updates automatically'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(tr('عند اكتشاف إصدار جديد يبدأ تنزيله في الخلفية دون تثبيته تلقائياً.', 'When a new version is found, download it in the background. Installation still requires your approval.'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.4)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            ),
          ),
          const SizedBox(height: 12),
          if (_checking && check == null)
            const Padding(padding: EdgeInsets.all(26), child: Center(child: CircularProgressIndicator()))
          else if (check != null && !hasUpdate)
            _statusCard(context, icon: Icons.check_circle_outline_rounded, title: tr('أنت تستخدم أحدث إصدار', 'You are using the latest version'), detail: tr('الإصدار ${check.installedVersion} هو أحدث إصدار منشور حالياً.', 'Version ${check.installedVersion} is currently the latest published version.'), success: true)
          else if (manifest != null && hasUpdate) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: colors.primary.withValues(alpha: .30))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(tr('يتوفر تحديث جديد', 'A new update is available'), style: TextStyle(color: colors.onSurface, fontSize: 17, fontWeight: FontWeight.w900))),
                  if (manifest.forceUpdate) Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.red.withValues(alpha: .12), borderRadius: BorderRadius.circular(30)), child: Text(tr('مطلوب', 'Required'), style: const TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 10),
                Text('${manifest.latestVersion}  •  ${manifest.releaseDate}', style: TextStyle(color: colors.primary, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Text(tr('ما الجديد؟', 'What’s new?'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 7),
                if (manifest.releaseNotes.isEmpty) Text(tr('تحسينات وإصلاحات عامة.', 'General improvements and fixes.'), style: TextStyle(color: colors.onSurfaceVariant, height: 1.5)),
                ...manifest.releaseNotes.map((note) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.check_rounded, color: appPalette.icon, size: 18),
                    const SizedBox(width: 7),
                    Expanded(child: Text(note, style: TextStyle(color: colors.onSurfaceVariant, height: 1.45))),
                  ]),
                )),
                if (_downloading) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: progress),
                  Text('${_formatBytes(_speed.round())}/s', textDirection: TextDirection.ltr),
                  Wrap(spacing: 12, children: [
                    TextButton.icon(onPressed: _controlBusy ? null : () => _control(_downloadStatus == 'USER_PAUSED' ? 'resume' : 'pause'),
                      icon: Icon(_downloadStatus == 'USER_PAUSED' ? Icons.play_arrow_rounded : Icons.pause_rounded),
                      label: Text(_downloadStatus == 'USER_PAUSED' ? tr('استكمال', 'Resume') : tr('إيقاف مؤقت', 'Pause'))),
                    TextButton.icon(onPressed: _controlBusy ? null : () => _control('cancel'), icon: const Icon(Icons.close_rounded), label: Text(tr('إلغاء التنزيل', 'Cancel download'))),
                  ]),

                  const SizedBox(height: 7),
                  Text(
                    _downloadStatus == 'USER_PAUSED'
                        ? tr('التنزيل متوقف مؤقتًا. اضغط استكمال للمتابعة.', 'Download paused. Tap Resume to continue.')
                        : _downloadStatus == 'PAUSED'
                        ? tr('التنزيل متوقف مؤقتاً بواسطة Android وسيُستأنف عند توفر الاتصال المناسب.', 'Android has temporarily paused the download. It will resume when conditions allow.')
                        : (_total > 0 ? '${_formatBytes(_received)} / ${_formatBytes(_total)}' : _formatBytes(_received)),
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
                  ),
                ],
                if (_downloaded != null && !_downloading) ...[
                  const SizedBox(height: 14),
                  Row(children: [Icon(Icons.verified_rounded, color: appPalette.icon), const SizedBox(width: 7), Expanded(child: Text(tr('تم تنزيل الملف والتحقق من سلامته', 'File downloaded and verified'), style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700, fontSize: 12)))]),
                  Text(_formatBytes(_downloaded!.bytes), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _downloading || _installing
                        ? null
                        : _downloaded == null
                            ? _downloadUpdate
                            : (_canInstall ? _installDownloaded : _openInstallPermission),
                    icon: Icon(_downloaded != null
                        ? (_canInstall ? Icons.install_mobile_rounded : Icons.security_rounded)
                        : Icons.download_rounded),
                    label: Text(_downloading
                        ? tr('جارٍ تحميل التحديث...', 'Downloading update…')
                        : _installing
                            ? tr('جارٍ فتح المثبّت...', 'Opening installer…')
                            : _downloaded != null
                                ? (_canInstall
                                    ? tr('تثبيت التحديث', 'Install update')
                                    : tr('السماح بالتثبيت أولاً', 'Allow installs first'))
                                : tr('تحميل التحديث', 'Download update')),
                  ),
                ),
                if (!_canInstall && !_downloading && _downloaded != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(onPressed: _openInstallPermission, icon: const Icon(Icons.security_rounded, size: 17), label: Text(tr('السماح بالتثبيت من قُوت', 'Allow installs from Qoout'))),
                  Text(tr('يلزم السماح لقُوت بتثبيت التطبيقات من هذا المصدر من إعدادات Android.', 'Allow Qoout to install apps from this source in Android settings.'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
                ],
              ]),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            _statusCard(context, icon: Icons.error_outline_rounded, title: tr('تعذّر التحقق من التحديث', 'Could not check for updates'), detail: _error!, success: false),
          ],
          if (!qooutUpdateIsConfigured) ...[
            const SizedBox(height: 12),
            _statusCard(
              context,
              icon: Icons.link_rounded,
              title: tr('يلزم إعداد رابط التحديث', 'Update link needs configuration'),
              detail: tr('ضع رابط المشاركة العام لملف qoout_update.json في lib/update_config.dart ثم أعد بناء التطبيق.', 'Set the public share link for qoout_update.json in lib/update_config.dart, then rebuild the app.'),
              success: false,
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _checking || !_service.isConfigured ? null : _checkForUpdates,
            icon: const Icon(Icons.cloud_sync_rounded),
            label: Text(tr('التحقق الآن', 'Check now')),
          ),
        ],
      ),
    );
  }

  Widget _infoCard(BuildContext context, {required String title, required String value, required IconData icon}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.outlineVariant.withValues(alpha: .55))),
      child: Row(children: [Icon(icon, color: appPalette.icon), const SizedBox(width: 12), Expanded(child: Text(title, style: TextStyle(color: colors.onSurfaceVariant))), Text(value, style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w900))]),
    );
  }

  Widget _statusCard(BuildContext context, {required IconData icon, required String title, required String detail, required bool success}) {
    final colors = Theme.of(context).colorScheme;
    final color = success ? colors.primary : colors.error;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: color.withValues(alpha: .07), borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withValues(alpha: .24))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: color), const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w900)), const SizedBox(height: 5), Text(detail, style: TextStyle(color: colors.onSurfaceVariant, height: 1.5, fontSize: 12))]))]),
    );
  }
}
