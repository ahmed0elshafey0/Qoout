import '../../qoout_svg_icons.dart';
import 'package:flutter/material.dart' hide Text;
import '../../qoout_numerals.dart';
import 'package:qcf_quran/qcf_quran.dart';

import '../../app_localizations.dart';
import '../../tafsir/tafsir_catalog.dart' show quranVerseCounts;
import '../../tafsir/tafsir_theme.dart' show TafsirTheme;
import '../reader_palette.dart';
import 'audio_catalog.dart';
import 'audio_engine.dart';
import 'audio_models.dart';

String audioVerseLabel(AudioVerse v) =>
    '${isEnglish ? getSurahNameEnglish(v.surah) : getSurahNameArabic(v.surah)}: ${v.ayah}';

String reciterSearchKey(String value) => value
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670ـ]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ى', 'ي').toLowerCase();

class QuranRecitersPage extends StatelessWidget {
  const QuranRecitersPage({super.key, required this.palette, required this.pageStart});
  final QuranReaderPalette palette;
  final AudioVerse pageStart;
  @override
  Widget build(BuildContext context) => TafsirTheme(
    palette: palette,
    child: Scaffold(
      appBar: AppBar(title: Text(tr('اختيار القارئ', 'Choose reciter'))),
      body: AnimatedBuilder(
        animation: QuranAudioController.instance,
        builder: (context, _) => ListView(children: [
          ListTile(
            key: const ValueKey('tafsir_audio_entry'),
            leading: QuranAudioController.instance.mukhtasar
                ? Icon(Icons.check_circle, color: palette.accent)
                : QooutIslamIcon('listening', color: palette.accent),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            title: Text(tr('المختصر الصوتي', 'Audio Mukhtasar'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(tr('صابر عبد الحكم وعبد الله الأسمري',
                  'Sabir Abd Al-Hakam and Abdullah Al-Asmari')),
            ),
            onTap: () {
              final controller = QuranAudioController.instance;
              final verse = controller.current ?? pageStart;
              Navigator.pop(context);
              controller.startMukhtasar(verse);
            },
          ),
          const Divider(height: 1),
          Padding(padding: const EdgeInsets.all(20), child: Text(tr('القراء المشهورون', 'Popular reciters'))),
          for (final id in popularQuranReciterIds)
            _reciterTile(context, quranReciterById(id), palette),
          const Divider(),
          ListTile(
            leading: QooutIslamIcon('qari', color: palette.accent),
            title: Text(tr('قارئ آخر', 'Another reciter')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final selected = await Navigator.push<QuranReciter>(context,
                MaterialPageRoute(builder: (_) => _AllRecitersPage(palette: palette)));
              if (selected != null && context.mounted) {
                Navigator.pop(context);
                QuranAudioController.instance.selectReciter(selected);
              }
            },
          ),
        ]),
      ),
    ),
  );
}

Widget _reciterTile(BuildContext context, QuranReciter reader, QuranReaderPalette palette,
    {bool returnSelection = false}) {
  final selected = QuranAudioController.instance.reciter.id == reader.id;
  final supported = reader.timingId != null;
  return ListTile(
    minVerticalPadding: 16,
    tileColor: selected ? palette.accent.withValues(alpha: .09) : null,
    leading: selected
        ? Icon(Icons.check_circle, color: palette.accent)
        : QooutIslamIcon('qari', color: supported ? palette.accent : palette.muted),
    title: Text(reader.label),
    subtitle: Text(supported ? reader.recording : tr('توقيت الآيات غير متاح لهذا التسجيل', 'Verse timings unavailable for this recording')),
    enabled: supported,
    onTap: supported ? () {
      if (returnSelection) {
        Navigator.pop(context, reader);
      } else {
        Navigator.pop(context);
        QuranAudioController.instance.selectReciter(reader);
      }
    } : null,
  );
}

class _AllRecitersPage extends StatefulWidget {
  const _AllRecitersPage({required this.palette});
  final QuranReaderPalette palette;
  @override
  State<_AllRecitersPage> createState() => _AllRecitersState();
}

class _AllRecitersState extends State<_AllRecitersPage> {
  String query = '';
  final scroll = ScrollController();
  final keys = <String, GlobalKey>{};
  @override
  void dispose() { scroll.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final readers = quranReciters.where((r) => r.timingId != null).where((r) => reciterSearchKey('${r.name} ${r.englishName}').contains(reciterSearchKey(query.trim()))).toList()
      ..sort((a,b) => reciterSearchKey(a.label).compareTo(reciterSearchKey(b.label)));
    final groups = <String, List<QuranReciter>>{};
    for (final reader in readers) {
      final letter = reciterSearchKey(reader.label).substring(0,1);
      groups.putIfAbsent(letter, () => []).add(reader);
      keys.putIfAbsent(letter, () => GlobalKey());
    }
    return TafsirTheme(palette: widget.palette, child: Scaffold(
      appBar: AppBar(title: Text(tr('كل القراء', 'All reciters'))),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: TextField(
          cursorColor: widget.palette.accent,
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(prefixIcon: Icon(Icons.search, color: widget.palette.accent),
            hintText: tr('ابحث باسم القارئ', 'Search reciter'), border: const OutlineInputBorder()),
        )),
        SizedBox(height: 48, child: ListView(scrollDirection: Axis.horizontal,
          children: [for (final letter in groups.keys) TextButton(
            onPressed: () {
              final target = keys[letter]?.currentContext;
              if (target != null) {
                Scrollable.ensureVisible(target,
                duration: const Duration(milliseconds: 300), alignment: 0);
              }
            }, child: Text(letter),
          )],
        )),
        Expanded(child: readers.isEmpty ? Center(child: Text(tr('لا توجد نتائج', 'No results'))) : SingleChildScrollView(
          controller: scroll,
          child: Column(children: [for (final entry in groups.entries) ...[
            Container(key: keys[entry.key], width: double.infinity, padding: const EdgeInsets.all(16),
              color: widget.palette.accent.withValues(alpha: .08),
              child: Text(entry.key, style: TextStyle(color: widget.palette.accent, fontWeight: FontWeight.bold))),
            for (final reader in entry.value) _reciterTile(context, reader, widget.palette, returnSelection: true),
          ]]),
        )),
      ]),
    ));
  }
}

class QuranRecitationSettingsPage extends StatefulWidget {
  const QuranRecitationSettingsPage({
    super.key,
    required this.palette,
    required this.initial,
  });
  final QuranReaderPalette palette;
  final AudioVerse initial;
  @override
  State<QuranRecitationSettingsPage> createState() =>
      _QuranRecitationSettingsPageState();
}

class _QuranRecitationSettingsPageState
    extends State<QuranRecitationSettingsPage> with WidgetsBindingObserver {
  final c = QuranAudioController.instance;
  late AudioVerse start, end;
  late bool repeatRange, repeatAyah, follow;
  late int repeatCount;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.refreshNotifications();
    final range = c.active ? c.range! : AudioRange.surah(widget.initial);
    start = range.start;
    end = range.end;
    repeatRange = c.repeatRange;
    repeatAyah = c.repeatAyah;
    repeatCount = c.repeatAyahCount;
    follow = c.followVerse;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) c.refreshNotifications();
  }

  Future<void> _choose(bool beginning) async {
    final verse = await showModalBottomSheet<AudioVerse>(
      context: context,
      isScrollControlled: true,
      backgroundColor: widget.palette.background,
      builder: (_) => _AudioVersePicker(
        palette: widget.palette,
        initial: beginning ? start : end,
      ),
    );
    if (!mounted || verse == null) return;
    setState(() {
      if (beginning) {
        start = verse;
      } else {
        end = verse;
      }
    });
  }

  @override
  Widget build(BuildContext context) => TafsirTheme(
        palette: widget.palette,
        child: Scaffold(
          appBar:
              AppBar(title: Text(tr('إعدادات التلاوة', 'Recitation settings'))),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (c.mukhtasarWholeSurah)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(tr(
                    'المختصر الصوتي بصوت صابر عبد الحكم وعبد الله الأسمري: يتم تحميل السورة كاملة أول مرة فقط، وبعدها تُشغَّل من الجهاز دون إنترنت. يبدأ من أول السورة بدون تتبع للآيات، ويمكن التقديم أو الرجوع ١٥ ثانية.',
                    'Sabir and Al-Asmari audio tafsir: the full surah downloads once, then plays offline from your device. It starts at the beginning without ayah tracking. You can seek ±15 seconds.',
                  )),
                ),
              _heading(tr('نطاق التلاوة', 'Recitation range')),
              ListTile(
                title: Text(tr('من', 'From')),
                subtitle: Text(audioVerseLabel(start)),
                trailing: const Icon(Icons.chevron_right),
                onTap: c.mukhtasarWholeSurah ? null : () => _choose(true),
              ),
              ListTile(
                title: Text(tr('إلى', 'To')),
                subtitle: Text(audioVerseLabel(end)),
                trailing: const Icon(Icons.chevron_right),
                onTap: c.mukhtasarWholeSurah ? null : () => _choose(false),
              ),
              if (start.compareTo(end) > 0)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    tr(
                      'نهاية التلاوة يجب أن تكون بعد البداية أو مساوية لها.',
                      'End must follow or equal the start.',
                    ),
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              _heading(tr('التكرار', 'Repeat')),
              SwitchListTile(
                title: Text(tr('تكرار النطاق', 'Repeat range')),
                subtitle: Text(
                  tr(
                    'إعادة النطاق حتى إيقاف التشغيل',
                    'Loop the range until stopped',
                  ),
                ),
                value: repeatRange,
                onChanged: (v) => setState(() => repeatRange = v),
              ),
              SwitchListTile(
                title: Text(tr('تكرار الآية', 'Repeat each ayah')),
                subtitle: Text(tr(
                  'كرر كل آية من ٢ إلى ١٠ مرات قبل الانتقال للآية التالية',
                  'Repeat each ayah 2 to 10 times before continuing',
                )),
                value: repeatAyah,
                onChanged: c.mukhtasarWholeSurah
                    ? null : (v) => setState(() => repeatAyah = v),
              ),
              if (repeatAyah && !c.mukhtasarWholeSurah)
                ListTile(
                  title: Text(tr('عدد مرات تكرار الآية', 'Ayah repetition count')),
                  trailing: DropdownButton<int>(
                    value: repeatCount,
                    items: [for (var n = 2; n <= 10; n++)
                      DropdownMenuItem(value: n, child: Text('$n'))],
                    onChanged: (n) {
                      if (n != null) setState(() => repeatCount = n);
                    },
                  ),
                ),
              _heading(tr('المصحف', 'Mushaf')),
              AnimatedBuilder(
                  animation: c,
                  builder: (context, _) => ListTile(
                      title: Text(tr('إشعار التلاوة وشاشة القفل',
                          'Playback notification and lock screen')),
                      subtitle: Text(c.notificationsBlocked
                          ? tr('الإشعارات مقفولة. اضغط لفتح إعداداتها.',
                              'Notifications are off. Tap to open settings.')
                          : tr('اسم السورة والقارئ وأدوات التشغيل',
                              'Surah, reciter and playback controls')),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: c.openNotificationSettings)),
              SwitchListTile(
                title: Text(
                  tr('متابعة الآية أثناء التلاوة', 'Follow the recited ayah'),
                ),
                value: follow,
                onChanged: c.mukhtasarWholeSurah
                    ? null : (v) => setState(() => follow = v),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: Text(c.mukhtasarWholeSurah
                      ? tr('حفظ الإعدادات', 'Save settings')
                      : tr('تشغيل النطاق', 'Play range')),
                  onPressed: start.compareTo(end) > 0
                      ? null
                      : () {
                          Navigator.pop(context);
                          c.configure(
                            selection: AudioRange(start, end),
                            repeatRange: repeatRange,
                            repeatAyah: repeatAyah,
                            repeatAyahCount: repeatCount,
                            followVerse: follow,
                          );
                        },
                ),
              ),
            ],
          ),
        ),
      );
  Widget _heading(String text) => Container(
        color: widget.palette.toolbar,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Text(
          text,
          style: TextStyle(
            color: widget.palette.text,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
}

class _AudioVersePicker extends StatefulWidget {
  const _AudioVersePicker({required this.palette, required this.initial});
  final QuranReaderPalette palette;
  final AudioVerse initial;
  @override
  State<_AudioVersePicker> createState() => _AudioVersePickerState();
}

class _AudioVersePickerState extends State<_AudioVersePicker> {
  late int surah, ayah;
  @override
  void initState() {
    super.initState();
    surah = widget.initial.surah;
    ayah = widget.initial.ayah;
  }

  @override
  Widget build(BuildContext context) => TafsirTheme(
        palette: widget.palette,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              24,
              24,
              24 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('اختيار الآية', 'Choose ayah'),
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: surah,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('السورة', 'Surah')),
                  items: List.generate(
                    114,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(
                        '${i + 1}. ${isEnglish ? getSurahNameEnglish(i + 1) : getSurahNameArabic(i + 1)}',
                      ),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        surah = value;
                        ayah = 1;
                      });
                    }
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  key: ValueKey(surah),
                  initialValue: ayah,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('الآية', 'Ayah')),
                  items: List.generate(
                    quranVerseCounts[surah - 1],
                    (i) =>
                        DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
                  ),
                  onChanged: (value) {
                    if (value != null) setState(() => ayah = value);
                  },
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, AudioVerse(surah, ayah)),
                  child: Text(tr('اختيار', 'Choose')),
                ),
              ],
            ),
          ),
        ),
      );
}
