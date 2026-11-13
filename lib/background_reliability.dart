import 'package:flutter/material.dart';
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
      await _channel.invokeMethod<void>(method);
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

    final problems = <String>[];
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
                color: needsAttention ? const Color(0xFFB87922) : colors.primary),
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
                    ? 'On $manufacturer devices, allow Auto-start and set Qoout battery use to Unrestricted when these options are available.'
                    : 'على أجهزة $manufacturer، يُفضّل السماح بالتشغيل التلقائي واختيار «بلا قيود» لاستخدام البطارية إن توفر الخياران.',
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
              if (hasStatus && !batteryOptimizationExempt)
                OutlinedButton.icon(
                  onPressed: _openingSettings ? null : () => _open('openBatteryOptimizationSettings'),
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
