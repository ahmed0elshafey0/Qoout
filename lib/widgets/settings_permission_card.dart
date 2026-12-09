import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../app_localizations.dart';
import '../qoout_prefs.dart';

class SettingsPermissionCard extends StatefulWidget {
  const SettingsPermissionCard({super.key, this.revision = 0});

  final int revision;

  @override
  State<SettingsPermissionCard> createState() => _SettingsPermissionCardState();
}

class _SettingsPermissionCardState extends State<SettingsPermissionCard>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.qoout/background');

  List<({String label, Future<void> Function() open})>? _actions;
  bool _failed = false;
  bool _opening = false;
  int _request = 0;
  Timer? _audioStatusTimer;
  String? _audioStatus;
  bool _checkingAudio = false;
  bool _requestingAudio = false;

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _refreshAudioStatus();
  }

  @override
  void didUpdateWidget(covariant SettingsPermissionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (Platform.isAndroid && oldWidget.revision != widget.revision) _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      _refreshAudioStatus();
    } else {
      _audioStatusTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _audioStatusTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refreshAudioStatus() async {
    if (_checkingAudio) return;
    _audioStatusTimer?.cancel();
    _checkingAudio = true;
    try {
      final status = await _channel.invokeMethod<String>('getAudioPackStatus');
      if (mounted && status != _audioStatus) {
        setState(() => _audioStatus = status);
      }
    } on PlatformException {
      // Keep the last known state and try again while the screen is visible.
    } finally {
      _checkingAudio = false;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (mounted &&
          (_audioStatus != 'ready') &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
        _audioStatusTimer = Timer(
          const Duration(seconds: 2),
          _refreshAudioStatus,
        );
      }
    }
  }

  Future<void> _requestAudio() async {
    setState(() => _requestingAudio = true);
    try {
      await _channel.invokeMethod<void>('requestAudioPack');
      await _refreshAudioStatus();
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'تعذر بدء تنزيل ملفات الصوت. حاول مرة أخرى.',
            'Could not start the audio download. Try again.',
          ))),
        );
      }
    } finally {
      if (mounted) setState(() => _requestingAudio = false);
    }
  }

  Future<void> _refresh() async {
    final request = ++_request;
    try {
      final status = await _channel.invokeMapMethod<String, dynamic>(
        'getSettingsPermissionStatus',
      );
      if (status == null) throw StateError('Missing permission status');
      final actions = <({String label, Future<void> Function() open})>[];
      void addSetting(String label, String method, [Object? arguments]) {
        actions.add((
          label: label,
          open: () async {
            await _channel.invokeMethod<void>(method, arguments);
          },
        ));
      }

      if (status['notificationsEnabled'] != true) {
        addSetting(
          tr('تفعيل الإشعارات', 'Enable notifications'),
          'openNotificationSettings',
        );
      } else {
        const prayerNames = {
          'fajr': ('الفجر', 'Fajr'),
          'dhuhr': ('الظهر', 'Dhuhr'),
          'asr': ('العصر', 'Asr'),
          'maghrib': ('المغرب', 'Maghrib'),
          'isha': ('العشاء', 'Isha'),
        };
        final byChannel = <String, List<String>>{};
        for (final issue in status['adhanSoundIssues'] as List? ?? const []) {
          if (issue is! Map) continue;
          final id = issue['channelId'];
          final name = prayerNames[issue['prayer']];
          if (id is String && name != null) {
            byChannel.putIfAbsent(id, () => []).add(tr(name.$1, name.$2));
          }
        }
        for (final entry in byChannel.entries) {
          final names = entry.value.join('، ');
          addSetting(
            tr('صوت قناة الأذان ($names)', 'Adhan channel sound ($names)'),
            'openAdhanChannelSettings',
            {'channelId': entry.key},
          );
        }
      }
      if (status['exactAlarmsAllowed'] != true) {
        addSetting(
          tr('السماح بالمنبّهات الدقيقة', 'Allow exact alarms'),
          'openExactAlarmSettings',
        );
      }
      if (status['backgroundRestricted'] == true) {
        addSetting(
          tr('إزالة قيود العمل في الخلفية', 'Remove background restrictions'),
          'openAppBatterySettings',
        );
      }
      if (status['batteryOptimizationExempt'] != true) {
        addSetting(
          tr('استثناء قُوت من تحسين البطارية', 'Allow battery exemption'),
          'requestIgnoreBatteryOptimization',
        );
      }

      final prefs = await QoootPrefs.instance();
      final source = prefs.getString('prayer_location_source');
      if (source != 'manual') {
        final permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          actions.add((
            label: tr('السماح بالموقع', 'Allow location'),
            open: () async {
              if (permission == LocationPermission.deniedForever ||
                  await Geolocator.requestPermission() ==
                      LocationPermission.deniedForever) {
                await Geolocator.openAppSettings();
              }
            },
          ));
        } else if (source == 'gps') {
          if (!await Geolocator.isLocationServiceEnabled()) {
            actions.add((
              label: tr('تشغيل خدمات الموقع', 'Enable location services'),
              open: () async {
                await Geolocator.openLocationSettings();
              },
            ));
          }
          if (permission != LocationPermission.always) {
            actions.add((
              label: tr(
                'السماح بالموقع في الخلفية',
                'Allow background location',
              ),
              open: () async {
                await Geolocator.openAppSettings();
              },
            ));
          }
        }
      }
      if (!mounted || request != _request) return;
      setState(() {
        _actions = actions;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _actions = null;
        _failed = true;
      });
    }
  }

  Future<void> _open(Future<void> Function() action) async {
    setState(() => _opening = true);
    try {
      await action();
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('تعذر فتح الإعداد', 'Could not open settings')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) return const SizedBox.shrink();
    final actions = _actions;
    final audioMissing = _audioStatus != null && _audioStatus != 'ready';
    final ready = actions?.isEmpty == true && !audioMissing;
    final color = ready ? const Color(0xFF36A269) : const Color(0xFFD1AC79);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: color.withValues(alpha: .22),
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  ready ? Icons.check_circle_outline : Icons.shield_outlined,
                  color: ready ? Theme.of(context).colorScheme.primary : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ready
                        ? tr(
                            'الأذونات المطلوبة مفعّلة',
                            'Required permissions are enabled',
                          )
                        : _failed
                        ? tr('تعذر فحص الأذونات', 'Could not check permissions')
                        : actions == null
                        ? tr('جارٍ فحص الأذونات…', 'Checking permissions…')
                        : tr('إعدادات تحتاج لمراجعة', 'Settings to review'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            if (audioMissing) ...[
              const SizedBox(height: 8),
              Text(tr('ملفات الصوت لم تُنزّل بعد', 'Audio files are not downloaded yet')),
              const SizedBox(height: 4),
              Text(switch (_audioStatus) {
                'downloading' => tr(
                  'جارٍ تنزيل ملفات الصوت في الخلفية…',
                  'Downloading audio files in the background…',
                ),
                'offline' => tr(
                  'سيبدأ التنزيل تلقائيًا عند الاتصال بالإنترنت.',
                  'The download starts automatically when you connect to the internet.',
                ),
                'retry' => tr(
                  'تعذر التنزيل. يمكنك المحاولة الآن، أو الانتظار لإعادة المحاولة تلقائيًا.',
                  'Download failed. Try now or wait for an automatic retry.',
                ),
                _ => tr(
                  'يمكنك بدء التنزيل الآن، أو تركه يبدأ تلقائيًا في الخلفية.',
                  'Start the download now or let it start automatically in the background.',
                ),
              }),
              if (_audioStatus == 'downloading')
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: LinearProgressIndicator(),
                )
              else
                TextButton.icon(
                  onPressed: _requestingAudio ? null : _requestAudio,
                  icon: const Icon(Icons.download_outlined),
                  label: Text(tr('تنزيل ملفات الصوت', 'Download audio files')),
                ),
            ],
            if (_failed)
              TextButton(
                onPressed: _refresh,
                child: Text(tr('إعادة الفحص', 'Check again')),
              ),
            if (actions != null && actions.isNotEmpty)
              for (final item in actions)
                TextButton.icon(
                  onPressed: _opening ? null : () => _open(item.open),
                  icon: const Icon(Icons.settings_outlined, size: 17),
                  label: Text(item.label),
                ),
          ],
        ),
      ),
    );
  }
}
