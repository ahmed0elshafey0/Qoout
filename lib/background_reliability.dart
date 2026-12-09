import 'reminder_collision_policy.dart';
import 'post_adhan_notification_policy.dart';
import 'dart:convert';
import 'qoout_prefs.dart';
import 'app_palette.dart';
import 'package:flutter/material.dart' hide Text;
import 'qoout_numerals.dart';
import 'package:flutter/services.dart';

import 'app_localizations.dart';

/// Shows the Android settings that can prevent scheduled reminders and adhan
/// alarms from being delivered reliably while Qoout is in the background.
class BackgroundReliabilityCard extends StatefulWidget {
  const BackgroundReliabilityCard({super.key});

  @override
  State<BackgroundReliabilityCard> createState() => _BackgroundReliabilityCardState();
}

class _BackgroundReliabilityCardState extends State<BackgroundReliabilityCard>
    with WidgetsBindingObserver {
  static const MethodChannel _channel = MethodChannel('com.qoout/background');

  Map<String, dynamic>? _status;
  bool _loading = true;
  bool _openingSettings = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('getBackgroundStatus');
      if (!mounted) return;
      setState(() {
        _status = result ?? <String, dynamic>{};
        _error = null;
        _loading = false;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message ?? error.code;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _open(String method) async {
    if (_openingSettings) return;
    setState(() => _openingSettings = true);
    try {
      if (method == 'openAutostartSettings') {
        await _channel.invokeMethod<bool>(method);
        await _refresh();
      } else {
        await _channel.invokeMethod<void>(method);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEnglish
              ? 'Could not open Android settings: ${error.message ?? error.code}'
              : 'تعذر فتح إعدادات Android: ${error.message ?? error.code}')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingSettings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_loading) {
      return Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Expanded(child: Text(isEnglish ? 'Checking background permissions…' : 'جارٍ فحص إعدادات العمل في الخلفية…')),
          ]),
        ),
      );
    }

    final status = _status ?? const <String, dynamic>{};
    final hasStatus = _status != null;
    final notificationsEnabled = !hasStatus || status['notificationsEnabled'] == true;
    final exactAlarmsAllowed = !hasStatus || status['exactAlarmsAllowed'] == true;
    final batteryOptimizationExempt = !hasStatus || status['batteryOptimizationExempt'] == true;
    final backgroundRestricted = hasStatus && status['backgroundRestricted'] == true;
    final manufacturer = (status['manufacturer'] as String? ?? '').trim();

    final wipeCount = (status['alarmWipeCount'] as num?)?.toInt() ?? 0;
    final lastWipe = (status['lastAlarmWipeAtMillis'] as num?)?.toInt() ?? 0;
    final recentWipe = wipeCount > 0 &&
        DateTime.now().millisecondsSinceEpoch - lastWipe < 7 * 24 * 3600 * 1000;
    final expiredCount = (status['expiredReminderCount'] as num?)?.toInt() ?? 0;
    final problems = <String>[];
    if (recentWipe) {
      problems.add(isEnglish
          ? 'Qoout detected missing alarm tokens on $wipeCount checks.'
          : 'اكتشف قُوت معرّفات منبّهات مفقودة في $wipeCount من مرات الفحص.');
    }
    if (expiredCount > 0) {
      problems.add(isEnglish ? '$expiredCount alarms exceeded their delivery window.'
          : 'وصل $expiredCount منبّه بعد مهلة التنفيذ.');
    }
    if (hasStatus && !notificationsEnabled) {
      problems.add(isEnglish ? 'Notifications are disabled for Qoout.' : 'إشعارات قُوت متوقفة من إعدادات الهاتف.');
    }
    if (hasStatus && !exactAlarmsAllowed) {
      problems.add(isEnglish ? 'Exact alarms are not allowed; prayer and reminder times may be delayed.' : 'إذن المنبهات الدقيقة غير متاح؛ قد تتأخر مواعيد الأذان والتنبيهات.');
    }
    if (backgroundRestricted) {
      problems.add(isEnglish ? 'Android reports that background activity is restricted.' : 'Android يبلّغ أن نشاط التطبيق في الخلفية مقيّد.');
    }
    if (hasStatus && !batteryOptimizationExempt) {
      problems.add(isEnglish
          ? 'Battery optimization is active. Some manufacturers may delay background work.'
          : 'تحسين البطارية مفعّل؛ وقد تؤخر بعض الشركات تشغيل المهام في الخلفية.');
    }

    final needsAttention = problems.isNotEmpty || _error != null;
    final showAutostart = status['autostartSettingsAvailable'] == true;
    final background = needsAttention
        ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF3A2D1B) : const Color(0xFFFFF5E7))
        : colors.surface;
    final border = needsAttention ? const Color(0xFFD69A42).withValues(alpha: .55) : colors.primary.withValues(alpha: .25);

    return Card(
      elevation: 0,
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(needsAttention ? Icons.warning_amber_rounded : Icons.verified_user_outlined,
                color: appPalette.icon),
            const SizedBox(width: 9),
            Expanded(child: Text(
              isEnglish ? 'Background operation' : 'العمل في الخلفية',
              style: const TextStyle(fontWeight: FontWeight.w800),
            )),
            IconButton(
              tooltip: isEnglish ? 'Refresh status' : 'تحديث الحالة',
              onPressed: _refresh,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ]),
          const SizedBox(height: 5),
          if (_error != null)
            Text(isEnglish ? 'Could not read Android status: $_error' : 'تعذر قراءة حالة Android: $_error')
          else if (!needsAttention)
            Text(isEnglish
                ? 'Qoout is ready to run in the background.'
                : 'التطبيق جاهز للعمل في الخلفية.')
          else ...[
            ...problems.map((message) => Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('•  '),
                Expanded(child: Text(message, style: const TextStyle(height: 1.45))),
              ]),
            )),
            if (manufacturer.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(isEnglish
                    ? 'On $manufacturer devices, set Qoout battery use to Unrestricted if the option is available.'
                    : 'على أجهزة $manufacturer، يُفضّل اختيار «بلا قيود» لاستخدام بطارية قُوت إذا توفر الخيار.',
                    style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant, height: 1.45)),
              ),
          ],
          if (needsAttention) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: _openingSettings ? null : () => _open('openAppBatterySettings'),
                icon: const Icon(Icons.battery_saver_outlined, size: 18),
                label: Text(isEnglish ? 'App battery settings' : 'إعدادات بطارية التطبيق'),
              ),
              if (showAutostart)
                OutlinedButton.icon(
                  onPressed: _openingSettings ? null : () => _open('openAutostartSettings'),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(isEnglish ? 'Auto-start' : 'التشغيل التلقائي'),
                ),
              if (hasStatus && !batteryOptimizationExempt)
                OutlinedButton.icon(
                  onPressed: _openingSettings ? null : () => _open('requestIgnoreBatteryOptimization'),
                  icon: const Icon(Icons.battery_charging_full_rounded, size: 18),
                  label: Text(isEnglish ? 'Battery optimization' : 'تحسين البطارية'),
                ),
              if (!exactAlarmsAllowed)
                OutlinedButton.icon(
                  onPressed: _openingSettings ? null : () => _open('openExactAlarmSettings'),
                  icon: const Icon(Icons.alarm_on_outlined, size: 18),
                  label: Text(isEnglish ? 'Allow exact alarms' : 'السماح بالمنبهات الدقيقة'),
                ),
              if (!notificationsEnabled)
                OutlinedButton.icon(
                  onPressed: _openingSettings ? null : () => _open('openNotificationSettings'),
                  icon: const Icon(Icons.notifications_active_outlined, size: 18),
                  label: Text(isEnglish ? 'Notification settings' : 'إعدادات الإشعارات'),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}


/// Read-only diagnostics. Opened from the bottom of "About the app".
/// No rescheduling, battery-setting changes or alarm registration happens here.
class TechnicalDiagnosticsPage extends StatefulWidget {
  const TechnicalDiagnosticsPage({super.key});

  @override
  State<TechnicalDiagnosticsPage> createState() => _TechnicalDiagnosticsPageState();
}

class _TechnicalDiagnosticsPageState extends State<TechnicalDiagnosticsPage> {
  static const _channel = MethodChannel('com.qoout/background');
  Map<String, dynamic> _background = {};
  Map<String, dynamic> _adhan = {};
  Map<String, dynamic> _reminders = {};
  Map<String, dynamic> _settings = {};
  Map<String, dynamic> _bootRecovery = {};
  Map<String, dynamic> _health = {};
  bool _busy = true;
  String? _error;

  @override
  void initState() { super.initState(); _refresh(); }

  Object? _jsonValue(Object? value) {
    if (value is Map) {
      return <String, dynamic>{
      for (final item in value.entries) item.key.toString(): _jsonValue(item.value),
    };
    }
    if (value is List) return value.map(_jsonValue).toList();
    return value;
  }

  void _removeOldDetails(Map<String, dynamic> section, String time, List<String> fields) {
    final at = section[time];
    final cutoff = DateTime.now().subtract(const Duration(hours: 48)).millisecondsSinceEpoch;
    if (at is int && at > 0 && at < cutoff) {
      section.remove(time);
      for (final field in fields) {
        section.remove(field);
      }
    }
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _busy = true);
    try {
      final values = await Future.wait([
        _channel.invokeMapMethod<String, dynamic>('getBackgroundStatus'),
        _channel.invokeMapMethod<String, dynamic>('getAdhanScheduleStatus'),
        _channel.invokeMapMethod<String, dynamic>('getReminderDiagnostics'),
        _channel.invokeMapMethod<String, dynamic>('getBootRestorationDiagnostics'),
        _channel.invokeMapMethod<String, dynamic>('getAlarmHealth'),
        _channel.invokeListMethod<dynamic>('getProcessExitDetails'),
      ]);
      final prefs = await QoootPrefs.instance();
      await prefs.reload();
      if (!mounted) return;
      setState(() {
        _background = _jsonValue({
          for (final e in (values[0] as Map<String, dynamic>? ?? const <String, dynamic>{}).entries)
            if ((values[4] as Map?)?.containsKey(e.key) != true) e.key: e.value,
          'recentProcessExits': values[5] ?? [],
        }) as Map<String, dynamic>;
        _adhan = _jsonValue(values[1] ?? {}) as Map<String, dynamic>;
        _reminders = _jsonValue(values[2] ?? {}) as Map<String, dynamic>;
        _bootRecovery = _jsonValue(values[3] ?? {}) as Map<String, dynamic>;
        _health = _jsonValue(values[4] ?? {}) as Map<String, dynamic>;
        _removeOldDetails(_bootRecovery, 'requestedAtMillis', ['broadcast', 'lastEnqueueAccepted']);
        _removeOldDetails(_bootRecovery, 'lastStartedAtMillis', []);
        _removeOldDetails(_bootRecovery, 'lastCompletedAtMillis', ['lastSuccess', 'lastError']);
        _removeOldDetails(_bootRecovery, 'lastStopAtMillis', ['lastStopReason']);
        _removeOldDetails(_reminders, 'lastReceivedAtMillis', ['lastExpectedAtMillis', 'lastReceivedGroup']);
        _removeOldDetails(_health, 'lastNativeJobCheckMillis', ['lastNativeJobFoundGap']);
        _removeOldDetails(_health, 'lastNativeTopUpMillis', ['lastNativeTopUpError']);
        final registered = (_adhan['successfulFutureRegistrations'] as int? ?? 0) +
            (_reminders['successfulFutureRegistrations'] as int? ?? 0);
        _settings = {
          'futureNativeAdhanAndReminders': registered,
          'futureKnownRequestsIncludingMaintenanceAndUpdate': registered +
              ((_health['maintenanceAlarmLastRequested'] == true) ? 1 : 0) +
              (((_health['dailyUpdateRequestedForMillis'] as int? ?? 0) > DateTime.now().millisecondsSinceEpoch) ? 1 : 0),
          'salawatEffectiveMinutes': (prefs.getInt('notify_salawat_interval_minutes') ?? 60).clamp(20, 1440),
          'generalEffectiveMinutes': effectiveGeneralDhikrIntervalMinutes(prefs.getInt('notify_floating_adhkar_interval_minutes') ?? 60),
          'iqamaMinutes': {for (final p in ['fajr','dhuhr','asr','maghrib','isha']) p: prefs.getInt('iqama_minutes_$p') ?? defaultIqamaMinutes[p]!},
          'reminderWindowStart': '${(prefs.getInt('notify_window_start_hour') ?? prefs.getInt('notify_salawat_start_hour') ?? 7).toString().padLeft(2,'0')}:${(prefs.getInt('notify_window_start_minute') ?? prefs.getInt('notify_salawat_start_minute') ?? 0).toString().padLeft(2,'0')}',
          'reminderWindowEnd': '${(prefs.getInt('notify_window_end_hour') ?? prefs.getInt('notify_salawat_end_hour') ?? 21).toString().padLeft(2,'0')}:${(prefs.getInt('notify_window_end_minute') ?? prefs.getInt('notify_salawat_end_minute') ?? 0).toString().padLeft(2,'0')}',
          'salawatEnabled': prefs.getBool('notify_salawat_enabled') ?? false,
          'morningEnabled': prefs.getBool('notify_morning_enabled') ?? false,
          'eveningEnabled': prefs.getBool('notify_evening_enabled') ?? false,
          'approachEnabled': prefs.getBool('notify_approach_enabled') ?? true,
          'iqamaEnabled': prefs.getBool('notify_iqama_enabled') ?? true,
          'schedulerSchema': prefs.getInt('notify_scheduler_schema_version'),
          'scheduleRefreshDueMillis': prefs.getInt('notify_schedule_refresh_due_ms'),
        };
        _error = null;
        _busy = false;
      });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _busy = false; });
    }
  }

  String _readValue(Object? value, String key) {
    if (value == null) return '—';
    if (key.toLowerCase().contains('millis') && value is num) {
      if (value <= 0) return '—';
      return DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal().toString().split('.').first;
    }
    if (key == 'nextByGroupMillis' && value is Map) {
      return value.entries.map((e) => '${e.key}  ${_readValue(e.value, "atMillis")}').join('\n');
    }
    if (value is Map || value is List) return const JsonEncoder.withIndent('  ').convert(value);
    return value.toString();
  }

  Widget _section(String title, Map<String, dynamic> values) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: .35))),
      child: Padding(padding: const EdgeInsets.all(13), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          for (final item in values.entries)
            if (item.key == 'upcomingByGroupMillis' || item.key == 'upcomingMillis')
              ExpansionTile(
                title: Text(isEnglish ? 'All upcoming times' : 'كل المواعيد القادمة'),
                children: [
                  for (final entry in (item.value is Map
                      ? (item.value as Map).entries
                      : {'adhan': item.value}.entries))
                    ListTile(title: Text(entry.key.toString()), subtitle: SelectableText(
                      (entry.value as List).map((t) => _readValue(t, 'atMillis')).join('\n'),
                      textDirection: TextDirection.ltr)),
                ],
              )
            else Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: Text(item.key, style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant, fontSize: 12))),
              const SizedBox(width: 8),
              Expanded(flex: 4, child: SelectableText(_readValue(item.value, item.key),
                textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12))),
            ]),
          ),
        ],
      )),
    );
  }

  Future<void> _copy() async {
    final body = const JsonEncoder.withIndent('  ').convert({
      'collectedAt': DateTime.now().toIso8601String(),
      'background': _background, 'adhan': _adhan,
      'reminders': _reminders, 'bootRecovery': _bootRecovery, 'alarmHealth': _health, 'settings': _settings,
    });
    await Clipboard.setData(ClipboardData(text: body));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(isEnglish ? 'Technical report copied.' : 'تم نسخ التقرير التقني.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(isEnglish ? 'Technical diagnostics' : 'تشخيص التطبيق التقني')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(isEnglish
          ? 'History covers the last 48 hours. Counts show future registrations recorded by Qoout. Use adb shell dumpsys alarm while the screen is locked to inspect Android’s pending alarms.'
          : 'السجل يغطي آخر 48 ساعة. الأعداد تخص المواعيد المستقبلية المسجّلة لدى قُوت. لفحص المنبّهات التي يحتفظ بها Android، استخدم adb shell dumpsys alarm والشاشة مقفولة.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 9),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh), label: Text(isEnglish ? 'Refresh' : 'تحديث')),
        OutlinedButton.icon(onPressed: _busy ? null : _copy,
          icon: const Icon(Icons.copy), label: Text(isEnglish ? 'Copy report' : 'نسخ التقرير')),
      ]),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      _section(isEnglish ? 'Background / permissions' : 'الخلفية والصلاحيات', _background),
      _section(isEnglish ? 'Registration and delivery' : 'تسجيل المنبّهات واستلامها', _health),
      _section(isEnglish ? 'Boot alarm restoration' : 'استعادة المنبهات بعد إعادة التشغيل', _bootRecovery),
      _section(isEnglish ? 'Adhan alarms / next fajr' : 'الأذان والفجر القادم', _adhan),
      _section(isEnglish ? 'Dhikr / iqama / deliveries' : 'الأذكار والإقامة وآخر الاستلامات', _reminders),
      _section(isEnglish ? 'Saved reminder settings' : 'إعدادات التذكير المحفوظة', _settings),
    ]),
  );
}
