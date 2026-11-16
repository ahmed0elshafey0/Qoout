import 'custom_adhan_page.dart';
import 'spoken_reminders_page.dart';
import 'notification_policy.dart';
import 'widgets/adhan_delivery_choice.dart';
import 'app_palette.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_localizations.dart';
import 'notification_service.dart';
import 'adhan_audio_service.dart';
import 'adhan_voice_catalog.dart';
import 'background_reliability.dart';
import 'qoout_prefs.dart';

class AzanSettingsPage extends StatefulWidget {
  const AzanSettingsPage({super.key});

  @override
  State<AzanSettingsPage> createState() => _AzanSettingsPageState();
}

class _AzanSettingsPageState extends State<AzanSettingsPage> {
  static const MethodChannel _backgroundChannel =
      MethodChannel('com.qoout/background');

  static const _prayers = <({String key, String ar, String en, IconData icon})>[
    (key: 'fajr', ar: 'الفجر', en: 'Fajr', icon: Icons.nightlight_round),
    (key: 'dhuhr', ar: 'الظهر', en: 'Dhuhr', icon: Icons.wb_sunny_outlined),
    (key: 'asr', ar: 'العصر', en: 'Asr', icon: Icons.sunny),
    (key: 'maghrib', ar: 'المغرب', en: 'Maghrib', icon: Icons.wb_twilight),
    (key: 'isha', ar: 'العشاء', en: 'Isha', icon: Icons.dark_mode_outlined),
  ];

  static List<AdhanVoiceOption> get _voices => AdhanVoiceCatalog.voices;
  final Map<String, String> _modes = {for (final p in _prayers) p.key: 'off'};
  final Map<String, String> _methods = {
    for (final p in _prayers) p.key: AdhanVoiceCatalog.defaultVoice
  };
  final Set<String> _saving = <String>{};
  String _delivery = 'notification';
  bool _loading = true;
  bool _previewBusy = false;
  String? _previewingPrayer;
  Set<String> _availableVoices = <String>{};

  @override
  void initState() {
    super.initState();
    AdhanAudioService.setPreviewCompletedHandler(
      () {
        if (mounted)
          setState(() {
            _previewingPrayer = null;
            _previewBusy = false;
          });
      },
      onFailed: (message) {
        if (!mounted) return;
        setState(() {
          _previewingPrayer = null;
          _previewBusy = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(isEnglish
                ? 'Adhan notification failed: $message'
                : 'تعذر تشغيل إشعار الأذان: $message')));
      },
    );
    _load();
  }

  Future<void> _load() async {
    final prefs = await QoootPrefs.instance();
    await CustomAdhanPage.refreshCatalog();
    await prefs.reload();
    _delivery = prefs.getString('qoout_adhan_delivery') ?? 'notification';
    try {
      _availableVoices = await AdhanAudioService.getAvailableVoices();
    } catch (_) {
      _availableVoices = <String>{};
    }
    for (final prayer in _prayers) {
      final mode = prefs.getString('azan_mode_${prayer.key}') ?? 'off';
      _modes[prayer.key] =
          const {'off', 'auto', 'adhan', 'system'}.contains(mode)
              ? mode
              : 'off';
      final storedVoice = prefs.getString('azan_voice_${prayer.key}');
      final migratedVoice =
          AdhanVoiceCatalog.resolveForPrayer(prayer.key, storedVoice);
      final savedMethod = prefs.getString('azan_method_${prayer.key}');
      _methods[prayer.key] =
          savedMethod == AdhanVoiceCatalog.systemNotification ||
                  mode == 'system'
              ? AdhanVoiceCatalog.systemNotification
              : AdhanVoiceCatalog.resolveForPrayer(
                  prayer.key, savedMethod ?? migratedVoice);
      if (storedVoice != migratedVoice)
        await prefs.setString('azan_voice_${prayer.key}', migratedVoice);
      if (savedMethod != _methods[prayer.key])
        await prefs.setString(
            'azan_method_${prayer.key}', _methods[prayer.key]!);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<bool> _ensureNotificationPermission() async {
    try {
      final status = await _backgroundChannel
          .invokeMapMethod<String, dynamic>('getBackgroundStatus');
      if (status?['notificationsEnabled'] == true) return true;
    } catch (_) {}
    try {
      return await DhikrNotifications.instance.requestPermission();
    } catch (_) {
      return false;
    }
  }

  Future<void> _savePrayer(
      ({String key, String ar, String en, IconData icon}) prayer) async {
    if (_saving.contains(prayer.key)) return;
    setState(() => _saving.add(prayer.key));
    try {
      final mode = _modes[prayer.key] ?? 'off';
      if (mode != 'off') {
        final granted = await _ensureNotificationPermission();
        if (!granted && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(tr(
                  'إشعارات الهاتف غير مفعّلة؛ لن يعمل الأذان حتى تسمح بها.'))));
        }
      }
      final method = _methods[prayer.key] ?? AdhanVoiceCatalog.defaultVoice;
      final systemMode = method == AdhanVoiceCatalog.systemNotification;
      final prefs = await QoootPrefs.instance();
      await prefs.setString('azan_method_${prayer.key}', method);
      await DhikrNotifications.instance.saveAzanPreference(
        prayerKey: prayer.key,
        mode: savedAdhanMode(enabled: mode != 'off', systemSound: systemMode),
        voice: systemMode ? AdhanVoiceCatalog.defaultVoice : method,
      );
      await DhikrNotifications.instance.scheduleSinglePrayerAdhan(prayer.key);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(isEnglish
                ? 'Could not update ${prayer.en}: $error'
                : 'تعذر تحديث أذان ${prayer.ar}: $error')));
    } finally {
      if (mounted) setState(() => _saving.remove(prayer.key));
    }
  }

  Future<void> _setEnabled(
      ({String key, String ar, String en, IconData icon}) prayer,
      bool enabled) async {
    if (_saving.contains(prayer.key)) return;
    setState(() {
      _modes[prayer.key] = enabled
          ? (_methods[prayer.key] == AdhanVoiceCatalog.systemNotification
              ? 'system'
              : 'adhan')
          : 'off';
      if (enabled && (_methods[prayer.key] ?? '').isEmpty)
        _methods[prayer.key] = AdhanVoiceCatalog.defaultVoice;
    });
    unawaited(_savePrayer(prayer));
  }

  Future<void> _setMethod(
      ({String key, String ar, String en, IconData icon}) prayer,
      String? method) async {
    if (method == null || _saving.contains(prayer.key)) return;
    setState(() {
      _methods[prayer.key] = method;
      if (_modes[prayer.key] != 'off')
        _modes[prayer.key] =
            method == AdhanVoiceCatalog.systemNotification ? 'system' : 'adhan';
    });
    unawaited(_savePrayer(prayer));
  }

  Future<void> _preview(
      ({String key, String ar, String en, IconData icon}) prayer) async {
    // The currently playing prayer must always be tappable to stop preview,
    // even while the global preview-busy flag is true.
    if (_previewingPrayer == prayer.key) {
      await _stopPreview();
      return;
    }
    if (_previewBusy) return;
    setState(() {
      _previewBusy = true;
      _previewingPrayer = prayer.key;
    });
    try {
      final method = _methods[prayer.key] ?? AdhanVoiceCatalog.defaultVoice;
      if (method != AdhanVoiceCatalog.systemNotification &&
          !_availableVoices.contains(method)) {
        throw PlatformException(
            code: 'ADHAN_RESOURCE_MISSING',
            message:
                'ملف الصوت غير موجود داخل APK. تأكد من مجلد azan ثم أعد البناء.');
      }
      await AdhanAudioService.preview(voice: method, prayerAr: prayer.ar);
    } catch (error) {
      if (mounted) {
        setState(() {
          _previewingPrayer = null;
          _previewBusy = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(isEnglish
                ? 'Notification preview failed: $error'
                : 'فشلت معاينة إشعار الأذان: $error')));
      }
    }
  }

  Future<void> _stopPreview() async {
    try {
      await AdhanAudioService.stopPreview();
    } catch (_) {}
    if (mounted)
      setState(() {
        _previewingPrayer = null;
        _previewBusy = false;
      });
  }

  @override
  void dispose() {
    AdhanAudioService.setPreviewCompletedHandler(null);
    if (_previewingPrayer != null) unawaited(AdhanAudioService.stopPreview());
    super.dispose();
  }

  Widget _buildPrayerCard(
      ({String key, String ar, String en, IconData icon}) prayer) {
    final colors = Theme.of(context).colorScheme;
    final mode = _modes[prayer.key] ?? 'off';
    final enabled = mode != 'off';
    final method = _methods[prayer.key] ?? AdhanVoiceCatalog.defaultVoice;
    final busy = _saving.contains(prayer.key);
    final options = <DropdownMenuItem<String>>[
      ..._voices.map((voice) => DropdownMenuItem(
          value: voice.key,
          child: Text(isEnglish ? voice.en : voice.ar,
              overflow: TextOverflow.ellipsis))),
      DropdownMenuItem(
          value: AdhanVoiceCatalog.systemNotification,
          child: Text(tr('تنبيه النظام', 'System notification sound'))),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
              color: Theme.of(context).dividerColor.withValues(alpha: .45))),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          Row(children: [
            CircleAvatar(
                backgroundColor: colors.primary.withValues(alpha: .10),
                child: Icon(prayer.icon, color: appPalette.icon)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(isEnglish ? prayer.en : prayer.ar,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 17))),
            Switch.adaptive(
                value: enabled,
                onChanged: (value) => _setEnabled(prayer, value)),
          ]),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 155),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: enabled
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          const SizedBox(height: 12),
                          Text(tr('طريقة التنبيه', 'Alert method'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('method_${prayer.key}_$method'),
                                  initialValue: options
                                          .any((item) => item.value == method)
                                      ? method
                                      : AdhanVoiceCatalog.defaultVoice,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                  ),
                                  items: options,
                                  onChanged: busy
                                      ? null
                                      : (value) => _setMethod(prayer, value),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: _previewingPrayer == prayer.key
                                    ? tr('إيقاف المعاينة', 'Stop preview')
                                    : tr('معاينة كإشعار',
                                        'Preview as notification'),
                                child: IconButton.filledTonal(
                                  onPressed: (_previewingPrayer == prayer.key ||
                                          !_previewBusy)
                                      ? () => _preview(prayer)
                                      : null,
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    fixedSize: const Size(48, 48),
                                    foregroundColor: colors.primary,
                                    backgroundColor:
                                        colors.primary.withValues(alpha: .10),
                                  ),
                                  icon: Icon(
                                    _previewingPrayer == prayer.key
                                        ? Icons.stop_rounded
                                        : Icons.notifications_active_outlined,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ])
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('إعدادات الأذان', 'Adhan settings'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                if (_availableVoices.length < _voices.length)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(14)),
                    child: Text(isEnglish
                        ? 'Some adhan MP3 files are missing from the APK. Confirm all nine files are directly inside the project-root azan folder, then rebuild.'
                        : 'بعض ملفات الأذان غير موجودة داخل APK. تأكد من وجود ملفات MP3 المطلوبة مباشرة داخل مجلد azan بجذر المشروع ثم أعد البناء.'),
                  ),
                const SizedBox(height: 12),
                const BackgroundReliabilityCard(),
                const SizedBox(height: 12),
                Card(child: ListTile(
                  leading: Icon(Icons.notifications_active_outlined, color: appPalette.icon),
                  title: Text(tr('تنبيه اقتراب الصلاة والإقامة', 'Prayer and iqama reminders')),
                  trailing: Icon(Icons.chevron_left, color: appPalette.icon),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SpokenRemindersPage())),
                )),
                const SizedBox(height: 12),
                AdhanDeliveryChoice(
                    value: _delivery,
                    onChanged: (value) async {
                      setState(() => _delivery = value);
                      await (await QoootPrefs.instance())
                          .setString('qoout_adhan_delivery', value);
                    }),
                const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                        'في وضع الصامت أو الاهتزاز يظهر إشعار الأذان دون صوت.')),
                ..._prayers.map(_buildPrayerCard),
                Card(child: ListTile(leading: Icon(Icons.audio_file_outlined, color: appPalette.icon),
                  title: Text(tr('أصوات الأذان المضافة', 'My adhan sounds')),
                  subtitle: Text(tr('إضافة ملف من الجهاز أو حذف صوت مضاف', 'Import or remove audio')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomAdhanPage())); if (mounted) await _load(); },
                )),
              ],
            ),
    );
  }
}
