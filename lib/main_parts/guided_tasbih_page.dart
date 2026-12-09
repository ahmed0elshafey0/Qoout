part of '../main.dart';

class _GuidedTasbihPage extends StatefulWidget {
  final String storageTitle;
  final String displayTitle;
  final List<_GuidedDhikrItem> items;

  const _GuidedTasbihPage({
    super.key,
    required this.storageTitle,
    required this.displayTitle,
    required this.items,
  });

  @override
  State<_GuidedTasbihPage> createState() => _GuidedTasbihPageState();
}

class _GuidedTasbihPageState extends State<_GuidedTasbihPage> with WidgetsBindingObserver {
  final Map<int, int> _counts = {};
  final ValueNotifier<int> _activeCount = ValueNotifier<int>(0);
  final ValueNotifier<double> _overallProgressValue = ValueNotifier<double>(0);
  final ValueNotifier<bool> _savingNotifier = ValueNotifier<bool>(false);
  final ScrollController _itemsScrollController = ScrollController();
  late final List<GlobalKey> _chipKeys;
  late final List<String> _chipLabels;
  double _swipeDistance = 0;
  String _loadedDate = _dateStamp(DateTime.now());
  String _afterPrayerCycleId = 'not_loaded';
  int _currentIndex = 0;
  bool _loading = true;
  bool _isSaving = false;
  bool _reviewMode = false;

  bool get _isAfterPrayer => widget.storageTitle == 'أذكار وأدعية بعد الصلاة';

  bool get _allCompleted => widget.items.isNotEmpty && widget.items.every((item) =>
    (_counts[item.storageIndex] ?? 0) >= item.entry.target);

  double get _overallProgress {
    if (widget.items.isEmpty) return 0;
    final total = widget.items.fold<double>(0, (sum, item) {
      final count = _counts[item.storageIndex] ?? 0;
      return sum + (count / item.entry.target).clamp(0.0, 1.0).toDouble();
    });
    return total / widget.items.length;
  }

  String _countKey(_GuidedDhikrItem item) {
    if (_isAfterPrayer) {
      return 'after_prayer_count_${item.storageIndex}_$_afterPrayerCycleId';
    }
    return 'dhikr_count_${widget.storageTitle}_${item.storageIndex}_$_loadedDate';
  }

  String _completionKey(_GuidedDhikrItem item, DateTime date) {
    final period = _isAfterPrayer ? _afterPrayerCycleId : _dateStamp(date);
    return 'dhikr_completed_${period}_${widget.storageTitle}_${item.storageIndex}';
  }

  @override
  void initState() {
    super.initState();
    _chipKeys = List.generate(widget.items.length, (_) => GlobalKey());
    _chipLabels = List.generate(widget.items.length, (index) =>
      _shortDhikrLabel(widget.items[index].entry, index));
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadCounts());
    AppTicker.instance.addListener(_onTick);
  }

  void _onTick(DateTime now) => unawaited(_refreshOnTick());

  Future<void> _refreshOnTick() async {
    if (_isAfterPrayer) {
      await _refreshAfterPrayerCycle();
    } else {
      final today = _dateStamp(DateTime.now());
      if (today != _loadedDate) {
        _loadedDate = today;
        await _loadCounts();
      }
    }
  }

  Future<void> _loadCounts() async {
    final prefs = await QoootPrefs.instance();
    if (_isAfterPrayer) {
      _afterPrayerCycleId = _afterPrayerCycleStamp(prefs, DateTime.now());
    }
    _loadedDate = _dateStamp(DateTime.now());
    final loaded = <int, int>{};
    for (final item in widget.items) {
      loaded[item.storageIndex] = prefs.getInt(_countKey(item)) ?? 0;
    }
    if (!mounted) return;
    final nextIndex = _firstIncompleteIndex(loaded);
    final nextItem = widget.items.isEmpty ? null : widget.items[nextIndex];
    final nextCount = nextItem == null ? 0 : (loaded[nextItem.storageIndex] ?? 0);
    var progressTotal = 0.0;
    if (widget.items.isNotEmpty) {
      for (final item in widget.items) {
        final count = loaded[item.storageIndex] ?? 0;
        progressTotal += (count / item.entry.target).clamp(0.0, 1.0).toDouble();
      }
      progressTotal /= widget.items.length;
    }
    _activeCount.value = nextCount;
    _overallProgressValue.value = progressTotal;
    setState(() {
      _counts
        ..clear()
        ..addAll(loaded);
      _currentIndex = nextIndex;
      _reviewMode = false;
      _loading = false;
    });
    _scrollToCurrentItem();
  }

  int _firstIncompleteIndex(Map<int, int> values) {
    for (var index = 0; index < widget.items.length; index++) {
      final item = widget.items[index];
      if ((values[item.storageIndex] ?? 0) < item.entry.target) return index;
    }
    return widget.items.isEmpty ? 0 : widget.items.length - 1;
  }

  Future<void> _refreshAfterPrayerCycle() async {
    if (!_isAfterPrayer || !mounted) return;
    final prefs = await QoootPrefs.instance();
    final currentCycle = _afterPrayerCycleStamp(prefs, DateTime.now());
    if (!mounted || currentCycle == _afterPrayerCycleId) return;
    _afterPrayerCycleId = currentCycle;
    await _loadCounts();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_isAfterPrayer) {
        unawaited(_refreshAfterPrayerCycle());
      } else if (_dateStamp(DateTime.now()) != _loadedDate) {
        unawaited(_loadCounts());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppTicker.instance.removeListener(_onTick);
    _itemsScrollController.dispose();
    _activeCount.dispose();
    _overallProgressValue.dispose();
    _savingNotifier.dispose();
    super.dispose();
  }

  void _scrollToCurrentItem() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_itemsScrollController.hasClients || _chipKeys.isEmpty) return;
      final target = _chipKeys[_currentIndex].currentContext?.findRenderObject();
      if (target == null || !target.attached) return;
      _itemsScrollController.position.ensureVisible(
        target,
        alignment: .5,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _selectItem(int index) {
    if (_isSaving || index < 0 || index >= widget.items.length) return;
    final selectedItem = widget.items[index];
    _activeCount.value = _counts[selectedItem.storageIndex] ?? 0;
    setState(() {
      _currentIndex = index;
      _reviewMode = _allCompleted;
    });
    _scrollToCurrentItem();
  }

  Future<void> _increment() async {
    if (_isSaving || _loading || widget.items.isEmpty) return;
    if (!_isAfterPrayer && _dateStamp(DateTime.now()) != _loadedDate) {
      await _loadCounts();
      if (!mounted || _loading) return;
    }
    if (_allCompleted) return;
    final itemIndexAtTap = _currentIndex;
    final item = widget.items[itemIndexAtTap];
    final current = _counts[item.storageIndex] ?? 0;
    if (current >= item.entry.target) return;
    final next = current + 1;
    final countKey = _countKey(item);
    final completionDate = DateTime.now();

    // Update only the small counter/progress subtrees. The routine page itself
    // is rebuilt only when the active dhikr changes or the routine completes.
    _isSaving = true;
    _savingNotifier.value = true;
    _counts[item.storageIndex] = next;
    _activeCount.value = next;
    _overallProgressValue.value = _overallProgress;

    try {
      final prefs = await QoootPrefs.instance();
      await prefs.setInt(countKey, next);

      if (next == item.entry.target) {
        final completedKey = _completionKey(item, completionDate);
        final alreadyCounted = prefs.getBool(completedKey) ?? false;
        if (!alreadyCounted) {
          await prefs.setBool(completedKey, true);
          final todayKey = _dailyDhikrKey(completionDate);
          final dailyCount = (prefs.getInt(todayKey) ?? 0) + 1;
          await prefs.setInt(todayKey, dailyCount);
          appDailyDhikrCount.value = dailyCount;
        }
        // A light confirmation pulse is emitted only after the final count
        // and its completion bookkeeping have both been saved.
        unawaited(_qooutHaptic('dhikrCompleted'));

        if (!mounted) return;
        final nextIncomplete = _nextIncompleteIndex(itemIndexAtTap + 1);
        if (nextIncomplete == -1) {
          setState(() => _reviewMode = false);
        } else {
          final nextItem = widget.items[nextIncomplete];
          _activeCount.value = _counts[nextItem.storageIndex] ?? 0;
          setState(() => _currentIndex = nextIncomplete);
          _scrollToCurrentItem();
        }
      }
    } catch (_) {
      if (!mounted) return;
      _counts[item.storageIndex] = current;
      _activeCount.value = current;
      _overallProgressValue.value = _overallProgress;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(isEnglish ? 'Could not save the counter. Please try again.' : 'تعذّر حفظ العداد. حاول مرة أخرى.'),
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      _isSaving = false;
      if (mounted) _savingNotifier.value = false;
    }
  }

  int _nextIncompleteIndex(int start) {
    for (var index = start; index < widget.items.length; index++) {
      final item = widget.items[index];
      if ((_counts[item.storageIndex] ?? 0) < item.entry.target) return index;
    }
    for (var index = 0; index < start && index < widget.items.length; index++) {
      final item = widget.items[index];
      if ((_counts[item.storageIndex] ?? 0) < item.entry.target) return index;
    }
    return -1;
  }

  Future<void> _resetCurrent() async {
    if (_isSaving || _loading || widget.items.isEmpty) return;
    final item = widget.items[_currentIndex];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('إعادة ضبط العداد')),
        content: Text(tr('هل تريد تصفير عداد هذا الذكر فقط؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('إلغاء'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: green),
            child: Text(tr('تصفير')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final key = _countKey(item);
    final wasReviewing = _reviewMode;
    _isSaving = true;
    _savingNotifier.value = true;
    _counts[item.storageIndex] = 0;
    _activeCount.value = 0;
    _overallProgressValue.value = _overallProgress;
    if (wasReviewing) {
      setState(() => _reviewMode = false);
    }
    try {
      final prefs = await QoootPrefs.instance();
      await prefs.remove(key);
    } finally {
      _isSaving = false;
      if (mounted) _savingNotifier.value = false;
    }
  }

  Future<void> _resetRoutine() async {
    if (_isSaving || _loading) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('إعادة الورد بالكامل؟')),
        content: Text(tr('سيتم تصفير عدادات هذا الورد فقط، ولن تتأثر بقية الأذكار.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('إلغاء'))),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: green),
            child: Text(tr('إعادة الورد')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final keys = widget.items.map(_countKey).toList(growable: false);
    final prefs = await QoootPrefs.instance();
    for (final key in keys) {
      await prefs.remove(key);
    }
    if (!mounted) return;
    for (final item in widget.items) {
      _counts[item.storageIndex] = 0;
    }
    _activeCount.value = 0;
    _overallProgressValue.value = 0;
    setState(() {
      _currentIndex = 0;
      _reviewMode = false;
    });
    _scrollToCurrentItem();
  }

  Future<void> _showDhikrDetails(DhikrEntry entry) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('فضل الذكر ومصدره'), style: TextStyle(
                color: Theme.of(sheetContext).colorScheme.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              )),
              const SizedBox(height: 14),
              Text(tr('الفضل'), style: TextStyle(color: green, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(entry.virtue, textDirection: TextDirection.rtl, style: TextStyle(
                color: Theme.of(sheetContext).colorScheme.onSurface,
                height: 1.8,
              )),
              const SizedBox(height: 14),
              Text(tr('المصدر'), style: TextStyle(color: green, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(entry.source, textDirection: TextDirection.rtl, style: TextStyle(
                color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                height: 1.7,
              )),
            ],
          ),
        ),
      ),
    );
  }

  String _shortDhikrLabel(DhikrEntry entry, int index) {
    final plain = entry.text.replaceAll('\n', ' ').trim();
    final words = plain.split(RegExp(r'\s+'));
    final shortText = words.take(2).join(' ');
    final compactText = shortText.length > 17 ? '${shortText.substring(0, 17)}…' : shortText;
    return '${index + 1}. $compactText';
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLanguage,
    builder: (context, _, __) => _buildLocalized(context),
  );

  Widget _buildLocalized(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentItem = widget.items.isEmpty ? null : widget.items[_currentIndex.clamp(0, widget.items.length - 1).toInt()];
    final target = currentItem?.entry.target ?? 1;
    final allDone = _allCompleted && !_reviewMode;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(widget.displayTitle), maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        actions: [
          if (currentItem != null && !allDone)
            IconButton(
              tooltip: tr('فضل الذكر ومصدره'),
              onPressed: () => _showDhikrDetails(currentItem.entry),
              icon: const Icon(Icons.info_outline_rounded),
            ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: appPalette.icon))
          : widget.items.isEmpty
              ? Center(child: Text(tr('لا توجد أذكار في هذه المجموعة.')))
              : allDone
                  ? _buildCompletionView(context)
                  : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _swipeDistance = 0,
                    onHorizontalDragUpdate: (details) => _swipeDistance += details.delta.dx,
                    onHorizontalDragEnd: (_) {
                      if (_swipeDistance.abs() < 36) return;
                      final rtl = Directionality.of(context) == TextDirection.rtl;
                      final next = (_swipeDistance > 0) == rtl;
                      _selectItem(_currentIndex + (next ? 1 : -1));
                    },
                    child: DhikrReaderLayout(
                      header: Column(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          height: 44,
                          child: LayoutBuilder(
                            builder: (context, bounds) => SingleChildScrollView(
                              controller: _itemsScrollController,
                              scrollDirection: Axis.horizontal,
                              padding: EdgeInsets.symmetric(horizontal: bounds.maxWidth / 2),
                              child: Row(
                                children: [
                                  for (var index = 0; index < widget.items.length; index++)
                                    Builder(builder: (context) {
                                      final item = widget.items[index];
                                      final isSelected = index == _currentIndex;
                                      final isDone = (_counts[item.storageIndex] ?? 0) >= item.entry.target;
                                      return Padding(
                                        key: _chipKeys[index],
                                        padding: const EdgeInsets.symmetric(horizontal: 2),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 138),
                                          child: ChoiceChip(
                                            selected: isSelected,
                                            showCheckmark: false,
                                            onSelected: (_) => _selectItem(index),
                                            selectedColor: green,
                                            backgroundColor: isDark ? appPalette.tone(Color(0xFF202D25)) : const Color(0xFFF0F2F0),
                                            side: BorderSide(color: isSelected ? green : Theme.of(context).dividerColor.withValues(alpha: .25)),
                                            label: Row(mainAxisSize: MainAxisSize.min, children: [
                                              SizedBox(
                                                width: isDone && !isSelected ? 18 : 0,
                                                height: 18,
                                                child: AnimatedSwitcher(
                                                  duration: const Duration(milliseconds: 135),
                                                  switchInCurve: Curves.easeOutCubic,
                                                  switchOutCurve: Curves.easeIn,
                                                  transitionBuilder: (child, animation) => FadeTransition(
                                                    opacity: animation,
                                                    child: ScaleTransition(scale: animation, child: child),
                                                  ),
                                                  child: isDone && !isSelected
                                                      ? Icon(Icons.check_circle_rounded, key: ValueKey('done'), size: 14, color: appPalette.icon)
                                                      : const SizedBox(key: ValueKey('not_done'), width: 0, height: 14),
                                                ),
                                              ),
                                              if (isDone && !isSelected) const SizedBox(width: 2),
                                              Flexible(child: Text(_chipLabels[index], maxLines: 1, overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: isSelected ? Colors.white : onSurface,
                                                ))),
                                            ]),
                                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                          ),
                                        ),
                                      );
                                    }),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 30,
                          child: ValueListenableBuilder<double>(
                            valueListenable: _overallProgressValue,
                            builder: (context, overallProgress, _) => Row(
                              children: [
                                Text(
                                  isEnglish
                                      ? 'Dhikr ${_currentIndex + 1} of ${widget.items.length}'
                                      : 'الذكر ${_currentIndex + 1} من ${widget.items.length}',
                                  maxLines: 1,
                                  style: TextStyle(color: onSurface, fontWeight: FontWeight.w800, fontSize: 12),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: LinearProgressIndicator(
                                      value: overallProgress,
                                      minHeight: 6,
                                      backgroundColor: isDark ? appPalette.tone(Color(0xFF26372E)) : const Color(0xFFF0F2F0),
                                      color: _dhikrProgressColor(overallProgress),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                SizedBox(
                                  width: 34,
                                  child: Text(
                                    isEnglish ? '${(overallProgress * 100).round()}%' : '${(overallProgress * 100).round()}٪',
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w700, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_isAfterPrayer) ...[
                          const SizedBox(height: 4),
                          SizedBox(
                            height: 18,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                _afterPrayerCycleId.startsWith('no_location_')
                                    ? (isEnglish ? 'Set your location to reset this routine at the next adhan.' : 'حدّد موقعك ليُعاد ضبط هذا الورد عند الأذان التالي.')
                                    : (isEnglish ? 'This routine resets at the next adhan.' : 'يُعاد ضبط هذا الورد عند الأذان التالي.'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 10),
                              ),
                            ),
                          ),
                        ],

                      ]),
                      text: currentItem!.entry.text,
                      counterBuilder: (context, ringSize) => _GuidedTasbihCounter(
                        countListenable: _activeCount, target: target, ringSize: ringSize,
                        isDark: isDark, isEnglish: isEnglish, countColor: onSurface,
                        onTap: _increment,
                      ),
                      note: Text(currentItem.entry.note, textAlign: TextAlign.center,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 10.5)),
                      controls: Row(
                                    children: [
                                      ValueListenableBuilder<int>(
                                        valueListenable: _activeCount,
                                        builder: (context, activeCount, _) => ValueListenableBuilder<bool>(
                                          valueListenable: _savingNotifier,
                                          builder: (context, isSaving, __) => IconButton.filledTonal(
                                            tooltip: tr('إعادة ضبط العداد'),
                                            onPressed: activeCount == 0 || isSaving ? null : _resetCurrent,
                                            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                                            padding: EdgeInsets.zero,
                                            style: IconButton.styleFrom(
                                              backgroundColor: isDark ? appPalette.tone(Color(0xFF26372E)) : const Color(0xFFF0F2F0),
                                              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                                            ),
                                            icon: const Icon(Icons.restart_alt_rounded, size: 21),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: TextButton.icon(
                                          onPressed: () => _showDhikrDetails(currentItem.entry),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 4),
                                            minimumSize: const Size(0, 44),
                                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                          icon: const Icon(Icons.info_outline_rounded, size: 20),
                                          label: Text(tr('الفضل والمصدر'), maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextButton.icon(
                                          onPressed: () => Navigator.push(context, FastPageRoute(
                                            builder: (_) => DhikrListPage(title: widget.storageTitle),
                                          )),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 4),
                                            minimumSize: const Size(0, 44),
                                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                          icon: const Icon(Icons.view_list_rounded, size: 20),
                                          label: Text(tr('جميع الأذكار'), maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                        ),
                                      ),
                                    ],
                                  ),
                    ),
                  ),
    );
  }

  Widget _buildCompletionView(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                color: isDark ? appPalette.tone(Color(0xFF203D2C)) : const Color(0xFFE4F1E8),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_rounded, color: appPalette.icon, size: 64),
            ),
            const SizedBox(height: 22),
            Text(tr('اكتمل الورد'), style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 23,
              fontWeight: FontWeight.w900,
            )),
            const SizedBox(height: 9),
            Text(
              isEnglish
                  ? 'You completed all ${widget.items.length} remembrances. May Allah accept from you.'
                  : 'أتممت جميع الأذكار وعددها ${widget.items.length}. تقبّل الله منك.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.7),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _selectItem(0),
                icon: const QooutAyahIcon(color: Colors.white, size: 18),
                label: Text(tr('مراجعة الأذكار')),
                style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _resetRoutine,
                icon: const Icon(Icons.restart_alt_rounded),
                label: Text(tr('إعادة الورد')),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => Navigator.push(context, FastPageRoute(
                builder: (_) => DhikrListPage(title: widget.storageTitle),
              )),
              icon: const Icon(Icons.view_list_rounded),
              label: Text(tr('عرض جميع الأذكار')),
            ),
          ],
        ),
      ),
    );
  }
}


/// A self-contained counter surface. A tap updates only this widget and the
/// routine progress notifier, avoiding a full-page rebuild on every count.
class _GuidedTasbihCounter extends StatelessWidget {
  const _GuidedTasbihCounter({
    required this.countListenable,
    required this.target,
    required this.ringSize,
    required this.isDark,
    required this.isEnglish,
    required this.countColor,
    required this.onTap,
  });

  final ValueListenable<int> countListenable;
  final int target;
  final double ringSize;
  final bool isDark;
  final bool isEnglish;
  final Color countColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: countListenable,
    builder: (context, count, _) => DhikrCounter(
      count: '$count',
      target: '$target',
      progress: (count / target).clamp(0.0, 1.0).toDouble(),
      ringSize: ringSize,
      isDark: isDark,
      isEnglish: isEnglish,
      countColor: countColor,
      onTap: onTap,
      showCompletion: count >= target,
    ),
  );
}
