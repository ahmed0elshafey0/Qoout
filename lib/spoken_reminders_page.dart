import 'qoout_svg_icons.dart';
import 'home_widget_service.dart';
import 'post_adhan_notification_policy.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter/material.dart' hide Text;
import 'qoout_numerals.dart';
import 'app_palette.dart';
import 'qoout_prefs.dart';
import 'notification_service.dart';

const salawatSounds = <String, String>{
  'system': 'صوت إشعارات النظام',
  'peace_on_mohamed_1': 'صلي علي محمد',
  'salawat_dakhin': 'هيثم الدخين',
  'salawat_dakhin_ibrahimic': 'هيثم الدخين - الصيغة الابراهيمية',
};
final iqamaSettingsChanged = ValueNotifier<int>(0);

class SpokenRemindersPage extends StatefulWidget {
  const SpokenRemindersPage({
    super.key,
    this.salawatOnly = false,
    this.embedded = false,
  });
  final bool salawatOnly;
  final bool embedded;
  @override
  State<SpokenRemindersPage> createState() => _SpokenRemindersState();
}

class _SpokenRemindersState extends State<SpokenRemindersPage> {
  bool loaded = false,
      busy = false,
      approach = false,
      iqama = false,
      spoken = false;
  String soundChoice = 'system';
  int lead = defaultPrayerApproachMinutes;
  final preview = ReminderSoundPreview();
  @override
  void dispose() {
    preview.dispose();
    super.dispose();
  }

  Future<void> listen(String recorded) async {
    try {
      await preview.play(recorded);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر تشغيل المعاينة. تأكد من وجود ملف الصوت ومن مستوى صوت الميديا.',
            ),
          ),
        );
      }
    }
  }

  final delays = <String, int>{};
  static const names = {
    'fajr': 'الفجر',
    'dhuhr': 'الظهر',
    'asr': 'العصر',
    'maghrib': 'المغرب',
    'isha': 'العشاء',
  };
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await QoootPrefs.instance();
    approach = p.getBool('notify_approach_enabled') ?? true;
    iqama = p.getBool('notify_iqama_enabled') ?? true;
    spoken = p.getBool('notify_salawat_spoken') ?? true;
    soundChoice =
        p.getString('notify_salawat_sound') ??
        (spoken ? 'peace_on_mohamed_1' : 'system');
    if (!salawatSounds.containsKey(soundChoice)) soundChoice = 'system';
    lead = p.getInt('notify_approach_minutes') ?? defaultPrayerApproachMinutes;
    for (final key in names.keys) {
      delays[key] = p.getInt('iqama_minutes_$key') ?? defaultIqamaMinutes[key]!;
    }
    if (mounted) setState(() => loaded = true);
  }

  Future<void> chooseSound(String value) async {
    setState(() {
      soundChoice = value;
      busy = true;
    });
    try {
      final p = await QoootPrefs.instance();
      await p.setString('notify_salawat_sound', value);
      await p.setBool('notify_salawat_spoken', value != 'system');
      await DhikrNotifications.instance.scheduleReminderGroup(
        'windowed',
        windowedKey: 'salawat',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تطبيق الصوت. أعد المحاولة.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final p = await QoootPrefs.instance();
      if (!widget.salawatOnly) {
        if ((approach || iqama) &&
            (p.getDouble('prayer_latitude') == null ||
                p.getDouble('prayer_longitude') == null)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'حدد موقعك أولًا من صفحة مواقيت الصلاة، ثم فعّل تنبيهات الصلاة والإقامة.',
                ),
              ),
            );
          }
          return;
        }
        await p.setBool('notify_approach_enabled', approach);
        await p.setBool('notify_iqama_enabled', iqama);
        await p.setInt('notify_approach_minutes', lead);
        await QooutHomeWidgetService.refreshPrayerTimes();
        for (final key in names.keys) {
          await p.setInt('iqama_minutes_$key', delays[key]!);
        }
        iqamaSettingsChanged.value++;
      } else {
        await p.setBool('notify_salawat_spoken', soundChoice != 'system');
        await p.setString('notify_salawat_sound', soundChoice);
      }
      if (widget.salawatOnly) {
        await DhikrNotifications.instance.scheduleReminderGroup(
          'windowed',
          windowedKey: 'salawat',
        );
      } else {
        await DhikrNotifications.instance.rescheduleSavedSettings();
      }
      if (mounted) {
        if (widget.embedded) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('تم حفظ الإعدادات')));
        } else {
          Navigator.pop(context);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم حفظ الاختيارات، وتعذر تحديث الجدولة. أعد المحاولة.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget minutes(
    String title,
    int value,
    ValueChanged<int> change, {
    int maximum = 120,
  }) => ListTile(
    title: Text(title),
    trailing: DropdownButton<int>(
      value: value,
      items: {value, ...List.generate(maximum, (i) => i + 1)}
          .toList()
          .map((v) => DropdownMenuItem(value: v, child: Text('$v دقيقة')))
          .toList(),
      onChanged: busy ? null : (v) => setState(() => change(v!)),
    ),
  );
  @override
  Widget build(BuildContext context) => widget.embedded
      ? _content(context)
      : Scaffold(
          appBar: AppBar(
            title: Text(
              widget.salawatOnly
                  ? 'صوت الصلاة على النبي ﷺ'
                  : 'تنبيهات الصلاة والإقامة',
            ),
          ),
          body: _content(context),
        );
  Widget _content(BuildContext context) => !loaded
      ? const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        )
      : ListView(
          shrinkWrap: widget.embedded,
          physics: widget.embedded
              ? const NeverScrollableScrollPhysics()
              : null,
          padding: const EdgeInsets.all(16),
          children: [
            if (!widget.salawatOnly) ...[
              SwitchListTile(
                activeTrackColor: appPalette.icon,
                title: const Text('تنبيه اقتراب الصلاة'),
                subtitle: const Text(
                  'تنبيه صوتي مع حديث عن الصلاة داخل الإشعار',
                ),
                value: approach,
                onChanged: busy ? null : (v) => setState(() => approach = v),
              ),
              if (approach)
                minutes('قبل الأذان بـ', lead, (v) => lead = v, maximum: 60),
              SwitchListTile(
                activeTrackColor: appPalette.icon,
                secondary: QooutIslamIcon('iqama', color: appPalette.icon),
                title: const Text('تنبيه إقامة الصلاة'),
                value: iqama,
                onChanged: busy ? null : (v) => setState(() => iqama = v),
              ),
              const Text('مدة الإقامة بعد الأذان'),
              for (final key in names.keys)
                minutes(names[key]!, delays[key]!, (v) => delays[key] = v),
            ] else ...[
              const Text(
                'يعمل مع تشغيل تذكير الصلاة على النبي ومواعيده في إعدادات الإشعارات.',
              ),
              RadioGroup<String>(
                groupValue: soundChoice,
                onChanged: (value) {
                  if (!busy && value != null) {
                    unawaited(chooseSound(value));
                  }
                },
                child: Column(
                  children: [
                    for (final entry in salawatSounds.entries)
                      RadioListTile<String>(
                        activeColor: appPalette.icon,
                        title: Text(entry.value),
                        value: entry.key,
                        enabled: !busy,
                        secondary: IconButton(
                          tooltip: 'معاينة',
                          icon: Icon(Icons.volume_up, color: appPalette.icon),
                          onPressed: () => listen(entry.key),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'في الصامت والاهتزاز يظهر إشعار فقط. الإقامة حسب المدة التي تحددها وليست موعد مسجد بعينه.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'جاري الحفظ…' : 'حفظ'),
            ),
          ],
        );
}

class ReminderSoundPreview {
  final player = AudioPlayer();
  Timer? timer;
  bool disposed = false;
  int _generation = 0;
  Future<void> _preparation = Future<void>.value();

  Future<void> stop() async {
    _generation++;
    timer?.cancel();
    if (!disposed) await player.stop();
  }

  Future<void> play(String recorded) {
    final token = ++_generation;
    timer?.cancel();
    bool current() => !disposed && token == _generation;
    // Serialize preparation only; play() completes when playback ends.
    final operation = _preparation.then((_) async {
      if (!current()) return;
      await player.stop();
      if (!current()) return;
      if (recorded != 'system') {
        final path = await const MethodChannel(
          'com.qoout/background',
        ).invokeMethod<String>('getRecordedSoundPath', {'sound': recorded});
        if (!current()) return;
        if (path == null) {
          throw StateError('ملفات الصوت لم تُنزّل بعد');
        }
        await player.setFilePath(path);
      } else {
        final uri = await const MethodChannel(
          'com.qoout/background',
        ).invokeMethod<String>('getNotificationSoundUri');
        if (!current()) return;
        if (uri == null || uri.isEmpty) {
          throw StateError('No system sound configured');
        }
        await player.setUrl(uri);
      }
      if (!current()) return;
      timer = Timer(const Duration(seconds: 30), () {
        if (current()) unawaited(stop());
      });
    });
    _preparation = operation.catchError((Object _) {});
    return operation.then((_) async {
      if (current()) await player.play();
    });
  }

  void dispose() {
    disposed = true;
    _generation++;
    timer?.cancel();
    unawaited(_preparation.whenComplete(player.dispose));
  }
}

class SalawatSoundChoiceRow extends StatefulWidget {
  const SalawatSoundChoiceRow({super.key});
  @override
  State<SalawatSoundChoiceRow> createState() => _SalawatSoundChoiceRowState();
}

class _SalawatSoundChoiceRowState extends State<SalawatSoundChoiceRow> {
  final preview = ReminderSoundPreview();
  String recorded = 'system';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await QoootPrefs.instance();
    if (mounted) {
      setState(
        () => recorded =
            p.getString('notify_salawat_sound') ??
            (p.getBool('notify_salawat_spoken') == false
                ? 'system'
                : 'peace_on_mohamed_1'),
      );
    }
  }

  @override
  void dispose() {
    preview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(Icons.volume_up_outlined, color: appPalette.icon),
    title: const Text('اختيار التنبيه'),
    subtitle: Text(salawatSounds[recorded] ?? salawatSounds['system']!),
    onTap: () async {
      await preview.stop();
      if (!context.mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SpokenRemindersPage(salawatOnly: true),
        ),
      );
      if (mounted) await load();
    },
    trailing: IconButton(
      tooltip: 'معاينة الصوت',
      icon: Icon(Icons.play_circle_outline, color: appPalette.icon),
      onPressed: () async {
        try {
          await preview.play(recorded);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'تعذر تشغيل المعاينة. تأكد من ملف الصوت ومستوى صوت الميديا.',
                ),
              ),
            );
          }
        }
      },
    ),
  );
}
