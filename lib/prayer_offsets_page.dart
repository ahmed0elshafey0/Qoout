import 'package:flutter/material.dart';

import 'app_localizations.dart';
import 'notification_service.dart';
import 'prayer_time_adjustments.dart';
import 'qoout_prefs.dart';

class PrayerOffsetsPage extends StatefulWidget {
  const PrayerOffsetsPage({super.key});

  @override
  State<PrayerOffsetsPage> createState() => _PrayerOffsetsPageState();
}

class _PrayerOffsetsPageState extends State<PrayerOffsetsPage> {
  late Map<String, int> _values;
  late Map<String, int> _savedValues;
  final Set<String> _savingKeys = <String>{};
  int _globalValue = PrayerTimeAdjustments.globalOffsetMinutes.value;
  int _savedGlobalValue = PrayerTimeAdjustments.globalOffsetMinutes.value;
  bool _savingGlobal = false;

  @override
  void initState() {
    super.initState();
    _values = Map<String, int>.from(PrayerTimeAdjustments.offsets.value);
    _savedValues = Map<String, int>.from(PrayerTimeAdjustments.offsets.value);
  }

  String _prayerName(String key) {
    const english = {
      'fajr': 'Fajr', 'dhuhr': 'Dhuhr', 'asr': 'Asr',
      'maghrib': 'Maghrib', 'isha': 'Isha',
    };
    return isEnglish ? english[key]! : prayerArabicNames[key]!;
  }

  Future<void> _savePrayer(String key) async {
    if (_savingKeys.contains(key)) return;
    final nextValue = _values[key] ?? 0;
    final previousSavedValue = _savedValues[key] ?? 0;
    if (nextValue == previousSavedValue) return;

    setState(() => _savingKeys.add(key));
    var preferenceSaved = false;
    try {
      await PrayerTimeAdjustments.saveOne(key, nextValue);
      preferenceSaved = true;

      final prefs = await QoootPrefs.instance();
      final latitude = prefs.getDouble('prayer_latitude');
      final longitude = prefs.getDouble('prayer_longitude');
      if (latitude != null && longitude != null) {
        await DhikrNotifications.instance.scheduleSinglePrayerTiming(key);
      }
      if (mounted) setState(() => _savedValues[key] = nextValue);
    } catch (error) {
      if (mounted) {
        if (!preferenceSaved) {
          setState(() => _values[key] = previousSavedValue);
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            preferenceSaved
                ? (isEnglish
                    ? 'The time was saved, but its reminders could not be refreshed: $error'
                    : 'تم حفظ التوقيت، لكن تعذر تحديث تنبيهات هذه الصلاة: $error')
                : (isEnglish
                    ? 'Could not save ${_prayerName(key)}: $error'
                    : 'تعذر حفظ توقيت ${_prayerName(key)}: $error'),
          ),
        ));
      }
    } finally {
      if (mounted) setState(() => _savingKeys.remove(key));
    }
  }

  Future<void> _saveGlobalOffset() async {
    if (_savingGlobal || _globalValue == _savedGlobalValue) return;
    setState(() => _savingGlobal = true);
    var preferenceSaved = false;
    try {
      await PrayerTimeAdjustments.saveGlobalOffset(_globalValue);
      preferenceSaved = true;
      final prefs = await QoootPrefs.instance();
      final latitude = prefs.getDouble('prayer_latitude');
      final longitude = prefs.getDouble('prayer_longitude');
      if (latitude != null && longitude != null) {
        // Reuse the existing prayer reminder scheduling path. Its adhan
        // implementation is unchanged; it simply receives the adjusted times.
        await DhikrNotifications.instance.schedulePrayerReminders(latitude, longitude);
      }
      if (mounted) setState(() => _savedGlobalValue = _globalValue);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(preferenceSaved
              ? (isEnglish
                  ? 'The global correction was saved, but prayer reminders could not be refreshed: $error'
                  : 'تم حفظ التصحيح العام، لكن تعذر تحديث تنبيهات الصلاة: $error')
              : (isEnglish
                  ? 'Could not save the global correction: $error'
                  : 'تعذر حفظ التصحيح العام: $error')),
        ));
      }
    } finally {
      if (mounted) setState(() => _savingGlobal = false);
    }
  }

  void _change(String key, int delta) {
    if (_savingKeys.contains(key)) return;
    final current = _values[key] ?? 0;
    final updated = (current + delta).clamp(-60, 60).toInt();
    if (updated == current) return;
    setState(() => _values[key] = updated);
  }

  Future<void> _resetAll() async {
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('إعادة ضبط جميع المواقيت', 'Reset all prayer times')),
        content: Text(tr(
          'سيتم إرجاع التصحيح العام وفروق الصلوات الخمس إلى صفر، مع تحديث التنبيهات المرتبطة بها. هل تريد المتابعة؟',
          'The global correction and all five individual prayer offsets will return to zero, and related reminders will be refreshed. Continue?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('إعادة الضبط', 'Reset')),
          ),
        ],
      ),
    );
    if (shouldReset != true || !mounted) return;

    for (final key in prayerOffsetKeys) {
      if (!mounted) return;
      if ((_values[key] ?? 0) != 0 || (_savedValues[key] ?? 0) != 0) {
        setState(() => _values[key] = 0);
        await _savePrayer(key);
      }
    }
    if (_globalValue != 0 || _savedGlobalValue != 0) {
      if (mounted) setState(() => _globalValue = 0);
      await _saveGlobalOffset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final anySaving = _savingKeys.isNotEmpty || _savingGlobal;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('ضبط يدوي لأوقات الصلاة', 'Manual prayer time adjustment')),
        actions: [
          TextButton(
            onPressed: anySaving ? null : _resetAll,
            child: Text(tr('إعادة ضبط الكل', 'Reset all')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              tr(
                'تُحسب مواقيت الصلاة أولًا من إحداثيات GPS وطريقة الحساب الحالية. عدّل الصلاة باستخدام + أو −، ثم اضغط زر الحفظ بجوارها. سيتم حفظ هذه الصلاة وحدها وتحديث تنبيهاتها فقط دون إعادة حفظ بقية الصلوات.',
                'Prayer times are first calculated from GPS coordinates and the current calculation method. Adjust a prayer with + or −, then tap its save button. Only that prayer and its alerts will be updated.',
              ),
              style: TextStyle(height: 1.6, color: colors.onSurface),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .4)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('التصحيح العام لجميع الصلوات', 'Global correction for all prayers'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                const SizedBox(height: 5),
                Text(
                  tr('يُضاف هذا التصحيح إلى المواقيت الأساسية، ثم يُضاف إليه تعديل كل صلاة بالدقائق. لا يغيّر طريقة الحساب أو الموقع.', 'This correction is added to the calculated times, then each prayer’s individual minute adjustment is applied. It does not change the calculation method or location.'),
                  style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.55),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  value: _globalValue,
                  decoration: InputDecoration(
                    labelText: tr('تقديم أو تأخير ساعة', 'Move times by one hour'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: [
                    DropdownMenuItem(value: 0, child: Text(tr('بدون تصحيح', 'No correction'))),
                    DropdownMenuItem(value: -60, child: Text(tr('تقديم ساعة (-60 دقيقة)', 'One hour earlier (-60 min)'))),
                    DropdownMenuItem(value: 60, child: Text(tr('تأخير ساعة (+60 دقيقة)', 'One hour later (+60 min)'))),
                  ],
                  onChanged: anySaving ? null : (value) { if (value != null) setState(() => _globalValue = value); },
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.icon(
                    onPressed: anySaving || _globalValue == _savedGlobalValue ? null : _saveGlobalOffset,
                    icon: _savingGlobal
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save_outlined),
                    label: Text(tr('حفظ التصحيح العام', 'Save global correction')),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          ...prayerOffsetKeys.map((key) {
            final value = _values[key] ?? 0;
            final busy = _savingKeys.contains(key);
            final valueLabel = value == 0
                ? tr('بدون تعديل', 'No adjustment')
                : value > 0
                    ? (isEnglish ? '+$value min' : '+$value دقيقة')
                    : (isEnglish ? '$value min' : '$value دقيقة');

            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .4)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_prayerName(key), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 3),
                          Text(valueLabel, style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: tr('تقديم دقيقة', 'Move 1 minute earlier'),
                      onPressed: busy || value <= -60 ? null : () => _change(key, -1),
                      icon: const Icon(Icons.remove),
                    ),
                    const SizedBox(width: 4),
                    IconButton.filledTonal(
                      tooltip: tr('تأخير دقيقة', 'Move 1 minute later'),
                      onPressed: busy || value >= 60 ? null : () => _change(key, 1),
                      icon: const Icon(Icons.add),
                    ),
                    const SizedBox(width: 2),
                    if (busy)
                      const SizedBox(
                        width: 42,
                        height: 42,
                        child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                      )
                    else
                      IconButton.filledTonal(
                        tooltip: tr('حفظ توقيت هذه الصلاة فقط', 'Save this prayer only'),
                        onPressed: anySaving || value == (_savedValues[key] ?? 0)
                            ? null
                            : () => _savePrayer(key),
                        style: IconButton.styleFrom(
                          foregroundColor: value == (_savedValues[key] ?? 0) ? colors.onSurfaceVariant : colors.primary,
                        ),
                        icon: Icon(
                          value == (_savedValues[key] ?? 0) ? Icons.check_rounded : Icons.save_outlined,
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
