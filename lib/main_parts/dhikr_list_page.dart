part of '../main.dart';

class DhikrListPage extends StatefulWidget {
  final String title;
  const DhikrListPage({super.key, required this.title});
  @override
  State<DhikrListPage> createState() => _DhikrListPageState();
}

class _DhikrListPageState extends State<DhikrListPage> with WidgetsBindingObserver {
  final Map<String, int> counts = {};
  final Map<String, bool> _expandedGroups = {};
  List<DhikrEntry> entries = [];
  bool loading = true;
  String _loadedDate = _dateStamp(DateTime.now());

  bool get isCustomList => widget.title == 'أذكاري الخاصة';
  bool get isAfterPrayerList => widget.title == 'أذكار وأدعية بعد الصلاة';
  String _afterPrayerCycleId = 'not_loaded';

  // The count key is computed several times per entry on every rebuild; the
  // formatted day stamp only changes at midnight, so format it once per day.
  int _stampDayCode = -1;
  String _stampValue = '';
  String _todayStamp() {
    final now = DateTime.now();
    final code = now.year * 10000 + now.month * 100 + now.day;
    if (code != _stampDayCode) {
      _stampDayCode = code;
      _stampValue = _dateStamp(now);
    }
    return _stampValue;
  }

  String _countKey(int index, DhikrEntry entry) {
    if (isAfterPrayerList) {
      return 'after_prayer_count_${index}_$_afterPrayerCycleId';
    }
    final date = _todayStamp();
    final storageIndex = _dhikrStorageIndex(widget.title, index);
    return isCustomList
        ? 'dhikr_custom_count_${entry.id}_$date'
        : 'dhikr_count_${widget.title}_${storageIndex}_$date';
  }

  String _completionKey(int index, DhikrEntry entry, DateTime date) {
    final storageIndex = _dhikrStorageIndex(widget.title, index);
    final identity = isCustomList ? 'custom_${entry.id}' : '${widget.title}_$storageIndex';
    final period = isAfterPrayerList ? _afterPrayerCycleId : _dateStamp(date);
    return 'dhikr_completed_${period}_$identity';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    AppTicker.instance.addListener(_onTick);
  }

  void _onTick(DateTime now) => unawaited(_refreshOnTick());

  Future<void> _refreshOnTick() async {
    if (isAfterPrayerList) {
      await _refreshAfterPrayerCycle();
    } else {
      final currentDate = _dateStamp(DateTime.now());
      if (currentDate != _loadedDate) {
        _loadedDate = currentDate;
        counts.clear();
        if (mounted) setState(() => loading = true);
        await _loadData();
      }
    }
  }

  /// Only the after-prayer collection uses a prayer-cycle key. When any next
  /// prayer time passes, its key changes and that collection starts at zero.
  /// Other dhikr collections keep their daily/custom keys and are untouched.
  Future<void> _refreshAfterPrayerCycle() async {
    if (!isAfterPrayerList || !mounted) return;
    final prefs = await QoootPrefs.instance();
    final currentCycle = _afterPrayerCycleStamp(prefs, DateTime.now());
    if (!mounted || currentCycle == _afterPrayerCycleId) return;
    _afterPrayerCycleId = currentCycle;
    counts.clear();
    setState(() => loading = true);
    await _loadData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isAfterPrayerList) {
      unawaited(_refreshAfterPrayerCycle());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppTicker.instance.removeListener(_onTick);
    super.dispose();
  }

  Future<void> _loadData() async {
    final prefs = await QoootPrefs.instance();
    if (isAfterPrayerList) {
      _afterPrayerCycleId = _afterPrayerCycleStamp(prefs, DateTime.now());
    }
    if (isCustomList) {
      final raw = prefs.getString('my_custom_adhkar_v1');
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw) as List;
          entries = decoded.map((e) => DhikrEntry(
            text: e['text'] as String,
            target: e['target'] as int,
            note: (e['note'] as String?) ?? 'ذِكر',
            id: (e['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
          )).toList();
        } catch (_) {
          entries = [];
        }
      }
    } else {
      entries = adhkarFor(widget.title);
    }
    for (var i = 0; i < entries.length; i++) {
      counts[_countKey(i, entries[i])] = prefs.getInt(_countKey(i, entries[i])) ?? 0;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _saveCustomEntries() async {
    final prefs = await QoootPrefs.instance();
    await prefs.setString('my_custom_adhkar_v1', jsonEncode(entries.map((e) => {
      'id': e.id, 'text': e.text, 'target': e.target, 'note': e.note,
    }).toList()));
  }

  Future<void> _increment(int index) async {
    final entry = entries[index];
    final key = _countKey(index, entry);
    final current = counts[key] ?? 0;
    if (current >= entry.target) return;
    final next = current + 1;
    setState(() => counts[key] = next);
    final prefs = await QoootPrefs.instance();
    await prefs.setInt(key, next);

    // The home-page total counts completed adhkar, not individual taps.
    // Each dhikr contributes once per day, even if its counter is reset later.
    if (next == entry.target) {
      final now = DateTime.now();
      final completedKey = _completionKey(index, entry, now);
      final alreadyCounted = prefs.getBool(completedKey) ?? false;
      if (!alreadyCounted) {
        await prefs.setBool(completedKey, true);
        final todayKey = _dailyDhikrKey(now);
        final dailyCount = (prefs.getInt(todayKey) ?? 0) + 1;
        await prefs.setInt(todayKey, dailyCount);
        appDailyDhikrCount.value = dailyCount;
      }
      unawaited(_qooutHaptic('dhikrCompleted'));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('أحسنت، اكتمل العدد المحدد لهذا الذكر.')),
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  Future<void> _reset(int index) async {
    final key = _countKey(index, entries[index]);
    setState(() => counts[key] = 0);
    final prefs = await QoootPrefs.instance();
    await prefs.remove(key);
  }

  Future<void> _showEditor({int? editIndex}) async {
    final old = editIndex == null ? null : entries[editIndex];
    final textController = TextEditingController(text: old?.text ?? '');
    final targetController = TextEditingController(text: old?.target.toString() ?? '33');
    final noteController = TextEditingController(text: old?.note ?? '');
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(old == null ? tr('إضافة ذكر جديد') : tr('تعديل الذكر')),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: textController,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: tr('نص الذكر'), border: OutlineInputBorder(), alignLabelWithHint: true),
              validator: (v) => v == null || v.trim().isEmpty ? tr('اكتب نص الذكر') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: targetController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: tr('عدد التكرار'), border: OutlineInputBorder()),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return n == null || n < 1 || n > 100000 ? tr('أدخل عددًا صحيحًا أكبر من صفر') : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: noteController,
              decoration: InputDecoration(labelText: tr('ملاحظة أو مصدر (اختياري)'), border: OutlineInputBorder()),
            ),
          ])),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
          }, child: Text(tr('حفظ'))),
        ],
      ),
    );

    if (result == true) {
      final updated = DhikrEntry(
        text: textController.text.trim(),
        target: int.parse(targetController.text.trim()),
        note: noteController.text.trim().isEmpty ? 'ذِكر' : noteController.text.trim(),
        id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      );
      setState(() {
        if (editIndex == null) {
          entries.add(updated);
        } else {
          final oldKey = _countKey(editIndex, entries[editIndex]);
          counts.remove(oldKey);
          entries[editIndex] = updated;
          counts[_countKey(editIndex, updated)] = 0;
        }
      });
      await _saveCustomEntries();
      if (editIndex != null) {
        final prefs = await QoootPrefs.instance();
        await prefs.remove(_countKey(editIndex, updated));
      }
    }
    textController.dispose();
    targetController.dispose();
    noteController.dispose();
  }

  Future<void> _deleteEntry(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('حذف الذكر')),
        content: Text(tr('هل أنت متأكد من حذف هذا الذكر؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('حذف'))),
        ],
      ),
    );
    if (confirmed != true) return;
    final key = _countKey(index, entries[index]);
    final prefs = await QoootPrefs.instance();
    await prefs.remove(key);
    setState(() {
      entries.removeAt(index);
      counts.remove(key);
    });
    await _saveCustomEntries();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLanguage,
    builder: (context, _, __) => _buildLocalizedContent(context),
  );

  Widget _buildLocalizedContent(BuildContext context) {
    final completed = entries.asMap().entries.where((e) =>
      (counts[_countKey(e.key, e.value)] ?? 0) >= e.value.target).length;
    final completionPercent = entries.isEmpty ? 0 : (completed * 100 / entries.length).round();
    final afterPrayerResetHint = _afterPrayerCycleId.startsWith('no_location')
        ? (isEnglish ? 'Set your location to reset progress at the next adhan.' : 'حدّد موقعك ليُعاد ضبط التقدم عند أذان الصلاة التالية.')
        : (isEnglish ? 'Progress resets automatically at the next adhan.' : 'يُعاد ضبط التقدم تلقائيًا عند أذان الصلاة التالية.');
    final progressDescription = isCustomList
        ? (isEnglish ? 'Add the remembrances you want to track and edit them anytime.' : 'أضف الأذكار التي ترغب في متابعتها، وعدّلها متى شئت.')
        : isAfterPrayerList
            ? (isEnglish ? '$completed of ${entries.length} remembrances completed · $completionPercent%. $afterPrayerResetHint' : 'أكملت $completed من ${entries.length} أذكار · $completionPercent٪. $afterPrayerResetHint')
            : (isEnglish ? '$completed of ${entries.length} remembrances completed · $completionPercent%' : 'أكملت $completed من ${entries.length} أذكار · $completionPercent٪');
    final groupedEntries = <String, List<MapEntry<int, DhikrEntry>>>{};
    for (final item in entries.asMap().entries) {
      groupedEntries.putIfAbsent(item.value.category, () => []).add(item);
    }
    // Built once per rebuild instead of once per dhikr card: ThemeData.copyWith
    // is expensive and every counter tap rebuilds this page.
    final tileTheme = Theme.of(context).copyWith(dividerColor: Colors.transparent);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(widget.title), style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (isCustomList)
            IconButton(
              tooltip: tr('إضافة ذكر'),
              onPressed: () => _showEditor(),
              icon: Icon(Icons.add_circle_outline, color: appPalette.icon),
            ),
        ],
      ),
      floatingActionButton: isCustomList && !loading
          ? FloatingActionButton.extended(
              onPressed: () => _showEditor(),
              backgroundColor: green,
              foregroundColor: Colors.white,
              icon: Icon(Icons.add),
              label: Text(tr('إضافة ذكر')),
            )
          : null,
      body: loading
          ? Center(child: CircularProgressIndicator(color: appPalette.icon))
          : ListView(
              padding: const EdgeInsets.fromLTRB(4, 20, 4, 90),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF1C3026)) : const Color(0xFFEAF2ED), borderRadius: BorderRadius.circular(18)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(isCustomList ? tr('قائمة أذكارك الخاصة') : tr('تابع أذكارك خطوة بخطوة'),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 7),
                    Text(progressDescription,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12, height: 1.55)),
                    if (!isCustomList) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: entries.isEmpty ? 0 : completed / entries.length,
                          minHeight: 7, backgroundColor: Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF34483B)) : const Color(0xFFFFFFFF), color: _dhikrProgressColor(entries.isEmpty ? 0 : completed / entries.length),
                        ),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 16),
                if (entries.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .45), width: .7)),
                    child: Column(children: [
                      Icon(Icons.edit_note_rounded, size: 48, color: appPalette.icon),
                      SizedBox(height: 10),
                      Text(tr('لم تُضف أي أذكار بعد'), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
                      SizedBox(height: 5),
                      Text(tr('اضغط على «إضافة ذكر» لبدء إنشاء قائمتك الخاصة.'), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                    ]),
                  ),
                ...groupedEntries.entries.map((group) {
                  final groupEntries = group.value;
                  final groupCompleted = groupEntries.where((item) {
                    final itemKey = _countKey(item.key, item.value);
                    return (counts[itemKey] ?? 0) >= item.value.target;
                  }).length;
                  final groupProgressSum = groupEntries.fold<double>(0, (sum, item) {
                    final itemKey = _countKey(item.key, item.value);
                    final itemCount = counts[itemKey] ?? 0;
                    final itemProgress = (itemCount / item.value.target).clamp(0.0, 1.0).toDouble();
                    return sum + itemProgress;
                  });
                  final groupProgress = groupEntries.isEmpty ? 0.0 : groupProgressSum / groupEntries.length;
                  final isExpanded = _expandedGroups[group.key] ?? true;
                  final groupColor = _dhikrProgressColor(groupProgress);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.fromLTRB(2, 10, 2, 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .35)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _expandedGroups[group.key] = !isExpanded),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          child: Row(children: [
                            Container(width: 4, height: 25, decoration: BoxDecoration(color: groupColor, borderRadius: BorderRadius.circular(4))),
                            const SizedBox(width: 9),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(tr(group.key), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
                                const SizedBox(height: 3),
                                Text(isEnglish ? '$groupCompleted of ${groupEntries.length} completed · ${(groupProgress * 100).round()}% progress' : 'اكتمل $groupCompleted من ${groupEntries.length} · التقدم ${(groupProgress * 100).round()}٪',
                                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 10)),
                              ],
                            )),
                            Icon(isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                              color: Theme.of(context).colorScheme.onSurfaceVariant, size: 24),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: groupProgress,
                          minHeight: 7,
                          backgroundColor: Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF26372E)) : const Color(0xFFF0F2F0),
                          color: groupColor,
                        ),
                      ),
                      if (isExpanded) ...[
                        const SizedBox(height: 12),
                        ...groupEntries.map((item) {
                          final index = item.key;
                          final entry = item.value;
                          final key = _countKey(index, entry);
                          final count = counts[key] ?? 0;
                          final isComplete = count >= entry.target;
                          final progress = (count / entry.target).clamp(0.0, 1.0).toDouble();
                          return RepaintBoundary(child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Material(
                              color: Theme.of(context).brightness == Brightness.dark ? appPalette.tone(Color(0xFF202D25)) : const Color(0xFFFBFCFB),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: isComplete ? green.withValues(alpha: .55) : Theme.of(context).dividerColor.withValues(alpha: .35)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: isComplete ? null : () => _increment(index),
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(children: [
                                    if (isCustomList)
                                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                                        IconButton(
                                          tooltip: tr('تعديل'),
                                          onPressed: () => _showEditor(editIndex: index),
                                          icon: Icon(Icons.edit_outlined, color: appPalette.icon),
                                        ),
                                        IconButton(
                                          tooltip: tr('حذف'),
                                          onPressed: () => _deleteEntry(index),
                                          icon: Icon(Icons.delete_outline, color: Colors.redAccent),
                                        ),
                                      ]),
                                    Text(
                                      entry.text,
                                      textDirection: TextDirection.rtl,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 21,
                                        height: 1.9,
                                        color: Theme.of(context).colorScheme.onSurface,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Theme(
                                      data: tileTheme,
                                      child: ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        childrenPadding: const EdgeInsets.only(bottom: 8),
                                        leading: Icon(Icons.info_outline, color: appPalette.icon, size: 19),
                                        title: Text(
                                          tr('فضل الذكر ومصدره'),
                                          style: TextStyle(
                                            color: Theme.of(context).colorScheme.onSurface,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        children: [
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              tr('الفضل'),
                                              style: TextStyle(color: green, fontWeight: FontWeight.bold, fontSize: 11),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            entry.virtue,
                                            textDirection: TextDirection.rtl,
                                            style: TextStyle(
                                              color: Theme.of(context).colorScheme.onSurface,
                                              fontSize: 12,
                                              height: 1.7,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              tr('المصدر'),
                                              style: TextStyle(color: green, fontWeight: FontWeight.bold, fontSize: 11),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            entry.source,
                                            textDirection: TextDirection.rtl,
                                            style: TextStyle(
                                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                                              fontSize: 11,
                                              height: 1.6,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        minHeight: 6,
                                        backgroundColor: Theme.of(context).brightness == Brightness.dark
                                            ? appPalette.tone(Color(0xFF26372E))
                                            : const Color(0xFFF0F2F0),
                                        color: _dhikrProgressColor(progress),
                                      ),
                                    ),
                                    const SizedBox(height: 15),
                                    Row(children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: count == 0 ? null : () => _reset(index),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                                            side: BorderSide(color: Theme.of(context).dividerColor),
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 13),
                                            minimumSize: const Size(0, 48),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                                              const Icon(Icons.restart_alt, size: 17),
                                              const SizedBox(width: 4),
                                              Text(tr('تصفير'), maxLines: 1, softWrap: false),
                                            ]),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        flex: 2,
                                        child: FilledButton(
                                          onPressed: isComplete ? null : () => _increment(index),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: green,
                                            disabledBackgroundColor: Theme.of(context).brightness == Brightness.dark
                                                ? appPalette.tone(Color(0xFF294334))
                                                : const Color(0xFFE9EFEA),
                                            foregroundColor: Colors.white,
                                            disabledForegroundColor: Theme.of(context).brightness == Brightness.dark
                                                ? appPalette.tone(Color(0xFFBCE8CB))
                                                : green,
                                            padding: const EdgeInsets.symmetric(vertical: 13),
                                          ),
                                          child: Text(
                                            isComplete ? tr('اكتمل الذكر ✓') : '${tr('تسجيل الذكر')}  $count / ${entry.target}',
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ),
                                    ]),
                                  ]),
                                ),
                              ),
                            ),
                          ));
                        }),
                      ],
                      const SizedBox(height: 8),
                    ]),
                  );
                }),
                const SizedBox(height: 6),
                Text(tr('يتم حفظ الأذكار المخصصة وتقدم العدّاد على هذا الجهاز تلقائيًا.'),
                  textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
              ],
            ),
    );
  }
}
