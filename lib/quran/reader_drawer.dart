import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import '../qoout_svg_icons.dart';
import 'package:qcf_quran/qcf_quran.dart';
import '../app_localizations.dart';
import '../notification_service.dart';
import 'hizb_markers.dart';
import 'khatma_store.dart';
import 'reader_palette.dart';

typedef QuranVersePosition = ({int surah, int ayah});

class QuranReaderDrawer extends StatefulWidget {
  const QuranReaderDrawer({
    super.key,
    required this.palette,
    required this.currentPage,
    required this.isOpen,
    required this.bookmarks,
    required this.favorites,
    required this.onClose,
    required this.onJump,
    required this.onChoosePage,
    required this.onRemoveBookmark,
    required this.onRemoveFavorite,
    required this.initialTab,
    required this.onTabChanged,
  });
  final QuranReaderPalette palette;
  final ValueListenable<int> currentPage;
  final ValueListenable<bool> isOpen;
  final Map<String, QuranVersePosition> bookmarks;
  final List<QuranVersePosition> favorites;
  final VoidCallback onClose, onChoosePage;
  final ValueChanged<int> onJump;
  final Future<void> Function(String) onRemoveBookmark;
  final Future<void> Function(int, int) onRemoveFavorite;
  final int initialTab;
  final ValueChanged<int> onTabChanged;
  @override
  State<QuranReaderDrawer> createState() => _QuranReaderDrawerState();
}

class _QuranReaderDrawerState extends State<QuranReaderDrawer> {
  late int _tab = widget.initialTab;
  late final _pages = PageController(initialPage: _tab, keepPage: false);
  bool _showHizbs = false,
      _editBookmarks = false,
      _creating = false,
      _busy = false;
  bool _khatmaReady = false;
  Object? _loadError;
  final _days = TextEditingController(text: '30');
  final _store = KhatmaStore.instance;
  QuranReaderPalette get p => widget.palette;
  static const _slots = <String, (String, String, Color)>{
    'red': ('الأحمر', 'Red', Color(0xFFE53935)),
    'yellow': ('الأصفر', 'Yellow', Color(0xFFD5AA19)),
    'green': ('الأخضر', 'Green', Color(0xFF43A047)),
    'blue': ('الأزرق', 'Blue', Color(0xFF1E88E5)),
  };
  @override
  void initState() {
    super.initState();
    widget.isOpen.addListener(_refreshWhenOpen);
    _store.addListener(_changed);
    unawaited(_loadKhatma());
  }

  void _refreshWhenOpen() {
    if (widget.isOpen.value && mounted) setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadKhatma() async {
    try {
      await _store.load();
      if (mounted) {
        setState(() {
          _khatmaReady = true;
          _loadError = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  @override
  void dispose() {
    widget.isOpen.removeListener(_refreshWhenOpen);
    _store.removeListener(_changed);
    _days.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant QuranReaderDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab && _tab != widget.initialTab) {
      _tab = widget.initialTab;
      if (_pages.hasClients) _pages.jumpToPage(_tab);
    }
  }

  void _selectPage(int tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    widget.onTabChanged(tab);
  }

  String _name(int surah) =>
      isEnglish ? getSurahNameEnglish(surah) : getSurahNameArabic(surah);
  TextStyle _style(
    double size, {
    bool muted = false,
    FontWeight weight = FontWeight.w500,
  }) => TextStyle(
    color: muted ? p.muted : p.text,
    fontSize: size,
    fontWeight: weight,
  );
  Widget _section(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
    child: Text(text, style: _style(13, muted: true)),
  );
  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: _style(13, muted: true),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final contentDirection = Directionality.of(context);
    final titles = [
      tr('الفهرس', 'Index'),
      tr('الختمة', 'Khatma'),
      tr('الفواصل', 'Bookmarks'),
      tr('الآيات المفضلة', 'Favorite verses'),
    ];
    final scheme =
        ColorScheme.fromSeed(
          seedColor: p.accent,
          brightness: p.dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: p.accent,
          surface: p.background,
          onSurface: p.text,
          onPrimary: p.dark ? Colors.black : Colors.white,
        );
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: p.background,
        dividerColor: p.text.withValues(alpha: .10),
      ),
      child: Drawer(
        width: (MediaQuery.sizeOf(context).width * .92)
            .clamp(0.0, 460.0)
            .toDouble(),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 20, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        titles[_tab],
                        style: _style(23, weight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('إغلاق', 'Close'),
                      onPressed: widget.onClose,
                      icon: Icon(Icons.close_rounded, color: p.accent),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: titles.length,
                    onPageChanged: _selectPage,
                    itemBuilder: (context, tab) => Directionality(
                      textDirection: contentDirection,
                      child: KeyedSubtree(
                        key: PageStorageKey('quran_drawer_tab_$tab'),
                        child: switch (tab) {
                          0 => _index(),
                          1 => _khatma(),
                          2 => _bookmarks(),
                          _ => _favorites(),
                        },
                      ),
                    ),
                  ),
                ),
              ),
              Directionality(
                textDirection: TextDirection.rtl,
                child: BottomNavigationBar(
                  key: const ValueKey('quran_drawer_navigation'),
                  type: BottomNavigationBarType.fixed,
                  currentIndex: _tab,
                  backgroundColor: p.toolbar,
                  elevation: 0,
                  selectedItemColor: p.accent,
                  unselectedItemColor: p.muted,
                  selectedFontSize: 11,
                  unselectedFontSize: 11,
                  onTap: (tab) {
                    if (_pages.hasClients) _pages.jumpToPage(tab);
                    _selectPage(tab);
                  },
                  items: [
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.format_list_bulleted_rounded),
                      label: tr('الفهرس', 'Index'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      activeIcon: const Icon(Icons.check_circle_rounded),
                      label: tr('الختمة', 'Khatma'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.bookmark_border_rounded),
                      activeIcon: const Icon(Icons.bookmark_rounded),
                      label: tr('الفواصل', 'Bookmarks'),
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(Icons.favorite_border_rounded),
                      activeIcon: const Icon(Icons.favorite_rounded),
                      label: tr('المفضلة', 'Favorites'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _index() {
    final active = (getPageData(widget.currentPage.value).first['surah'] as num)
        .toInt();
    final rows = <Widget>[];
    if (_showHizbs) {
      for (var index = 0; index < quranHizbStarts.length; index++) {
        final hizb = index + 1;
        final (surah, ayah) = quranHizbStarts[index];
        final page = getPageNumber(surah, ayah);
        rows.add(
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 8,
            ),
            leading: CircleAvatar(
              backgroundColor: p.toolbar,
              foregroundColor: p.text,
              child: Text('$hizb'),
            ),
            title: Text(tr('الحزب $hizb', 'Hizb $hizb'), style: _style(18)),
            subtitle: Text(
              '${_name(surah)} · ${tr('الآية', 'Ayah')} $ayah · ${tr('الصفحة', 'Page')} $page',
              style: _style(11, muted: true),
            ),
            onTap: () => widget.onJump(page),
          ),
        );
      }
    } else {
      for (var surah = 1; surah <= 114; surah++) {
        final firstPage = getPageNumber(surah, 1);
        final selected = active == surah;
        rows.add(
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            leading: CircleAvatar(
              radius: 17,
              backgroundColor: selected ? p.accent : p.toolbar,
              foregroundColor: selected
                  ? (p.dark ? Colors.black : Colors.white)
                  : p.text,
              child: Text('$surah', style: const TextStyle(fontSize: 13)),
            ),
            title: Text(_name(surah), style: _style(18)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(
                '${tr('الصفحة', 'Page')} $firstPage · ${getVerseCount(surah)} ${tr('آية', 'verses')}',
                style: _style(11, muted: true),
              ),
            ),
            onTap: () => widget.onJump(firstPage),
          ),
        );
      }
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: SizedBox(
            width: (MediaQuery.sizeOf(context).width * .70)
                .clamp(0.0, 260.0)
                .toDouble(),
            child: SegmentedButton<bool>(
              expandedInsets: EdgeInsets.zero,
              segments: [
                ButtonSegment(value: false, label: Text(tr('السور', 'Surahs'))),
                ButtonSegment(value: true, label: Text(tr('الأحزاب', 'Hizbs'))),
              ],
              selected: {_showHizbs},
              showSelectedIcon: false,
              onSelectionChanged: (values) =>
                  setState(() => _showHizbs = values.first),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: widget.onChoosePage,
              icon: const Icon(Icons.find_in_page_outlined, size: 18),
              label: Text(
                tr('انتقال إلى صفحة', 'Go to page'),
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
        Expanded(
          child: ListView(key: ValueKey(_showHizbs), children: rows),
        ),
      ],
    );
  }

  Widget _bookmarks() => ListView(
    children: [
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          onPressed: () => setState(() => _editBookmarks = !_editBookmarks),
          child: Text(_editBookmarks ? tr('تم', 'Done') : tr('تحرير', 'Edit')),
        ),
      ),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            for (final slot in _slots.entries)
              Builder(
                builder: (context) {
                  final position = widget.bookmarks[slot.key];
                  return ListTile(
                    key: ValueKey('quran_bookmark_${slot.key}'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    leading: Icon(
                      position == null
                          ? Icons.bookmark_border_rounded
                          : Icons.bookmark_rounded,
                      color: slot.value.$3,
                      size: 29,
                    ),
                    title: Text(
                      isEnglish ? slot.value.$2 : slot.value.$1,
                      style: _style(18, weight: FontWeight.w700),
                    ),
                    subtitle: position == null
                        ? null
                        : Text(
                            '${_name(position.surah)}: ${position.ayah} · ${tr('الصفحة', 'Page')} ${getPageNumber(position.surah, position.ayah)}',
                            style: _style(11, muted: true),
                          ),
                    onTap: position == null
                        ? null
                        : () => widget.onJump(
                            getPageNumber(position.surah, position.ayah),
                          ),
                    trailing: !_editBookmarks || position == null
                        ? null
                        : IconButton(
                            tooltip: tr('حذف الفاصل', 'Remove bookmark'),
                            onPressed: () => widget.onRemoveBookmark(slot.key),
                            icon: Icon(
                              Icons.close_rounded,
                              color: p.muted,
                              size: 19,
                            ),
                          ),
                  );
                },
              ),
          ],
        ),
      ),
    ],
  );

  Widget _favorites() => widget.favorites.isEmpty
      ? _empty(tr('لم تضف آيات للمفضلة بعد', 'No favorite verses yet'))
      : ListView(
          children: [
            for (final item in widget.favorites)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                leading: Icon(Icons.favorite_rounded, color: p.accent),
                title: Text(
                  '${_name(item.surah)} · ${tr('آية', 'Ayah')} ${item.ayah}',
                  style: _style(16),
                ),
                subtitle: Text(
                  getVerse(item.surah, item.ayah),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: _style(12, muted: true),
                ),
                onTap: () =>
                    widget.onJump(getPageNumber(item.surah, item.ayah)),
                trailing: IconButton(
                  tooltip: tr('إزالة من المفضلة', 'Remove favorite'),
                  onPressed: () =>
                      widget.onRemoveFavorite(item.surah, item.ayah),
                  icon: Icon(Icons.close_rounded, color: p.muted, size: 18),
                ),
              ),
          ],
        );

  Future<bool> _mutate(Future<void> Function() action) async {
    if (_busy || !mounted) return false;
    setState(() => _busy = true);
    try {
      await action();
      await DhikrNotifications.instance.scheduleReminderGroup('quran_khatma');
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'تعذر حفظ إعداد الختمة أو جدولة التذكير. حاول مجددًا.',
                'Could not save the khatma or schedule its reminder. Retry.',
              ),
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int? _duration() {
    final normalized = _days.text.replaceAllMapped(
      RegExp('[٠-٩]'),
      (m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
    );
    final value = int.tryParse(normalized.trim());
    return value != null && value >= 1 && value <= 604 ? value : null;
  }

  Future<void> _toggleReminder(bool enabled) async {
    if (enabled && !await DhikrNotifications.instance.requestPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'اسمح بالإشعارات من إعدادات الهاتف لتفعيل التذكير.',
                'Allow notifications in phone settings to enable reminders.',
              ),
            ),
          ),
        );
      }
      return;
    }
    if (mounted) await _mutate(() => _store.setReminder(enabled));
  }

  Future<void> _pickReminderTime() async {
    final plan = _store.plan;
    if (plan == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: plan.reminderHour,
        minute: plan.reminderMinute,
      ),
    );
    if (time != null && mounted) {
      await _mutate(
        () => _store.setReminder(
          plan.reminderEnabled,
          hour: time.hour,
          minute: time.minute,
        ),
      );
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: Theme.of(this.context).copyWith(
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: p.accent,
                brightness: p.dark ? Brightness.dark : Brightness.light,
              ).copyWith(
                primary: p.accent,
                surface: p.background,
                onSurface: p.text,
              ),
          dialogTheme: DialogThemeData(
            backgroundColor: p.background,
            surfaceTintColor: Colors.transparent,
          ),
        ),
        child: AlertDialog(
          title: Text(
            tr('حذف الختمة الحالية؟', 'Delete the current khatma?'),
            style: TextStyle(color: p.accent),
          ),
          content: Text(
            tr(
              'سيُلغى تذكيرها، وتظل الختمات المكتملة محفوظة.',
              'Its reminder will stop. Completed khatmas remain saved.',
            ),
            style: TextStyle(color: p.accent),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('حذف', 'Delete')),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) await _mutate(_store.deletePlan);
  }

  Widget _khatma() {
    if (_loadError != null) {
      return Center(
        child: TextButton(
          onPressed: _loadKhatma,
          child: Text(tr('إعادة المحاولة', 'Retry')),
        ),
      );
    }
    if (!_khatmaReady) {
      return Center(child: CircularProgressIndicator(color: p.accent));
    }
    final plan = _store.plan;
    if (_creating) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _creating = false),
              icon: const Icon(Icons.arrow_back_rounded),
              label: Text(tr('رجوع', 'Back')),
            ),
          ),
          Text(
            tr('ختمة جديدة', 'New khatma'),
            style: _style(22, weight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          Text(
            tr(
              'في كام يوم تحب تختم القرآن؟',
              'In how many days would you like to finish?',
            ),
            style: _style(15),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final days in [7, 15, 30, 60])
                ChoiceChip(
                  label: Text(tr('$days يوم', '$days days')),
                  labelStyle: TextStyle(color: p.text),
                  color: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.selected)
                        ? Color.alphaBlend(p.accent.withValues(alpha: .20), p.card)
                        : p.card),
                  checkmarkColor: p.accent,
                  side: BorderSide(
                    color: _days.text == '$days'
                        ? p.accent
                        : p.text.withValues(alpha: .20),
                  ),
                  selected: _days.text == '$days',
                  onSelected: (_) => setState(() => _days.text = '$days'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            key: const ValueKey('khatma_days'),
            controller: _days,
            keyboardType: TextInputType.number,
            style: TextStyle(color: p.text),
            cursorColor: p.accent,
            decoration: InputDecoration(
              filled: true,
              fillColor: p.card,
              labelStyle: TextStyle(color: p.text.withValues(alpha: .74)),
              floatingLabelStyle: TextStyle(color: p.accent),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: p.text.withValues(alpha: .32)),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: p.accent, width: 1.5),
              ),
              labelText: tr(
                'المدة بالأيام (1–604)',
                'Duration in days (1–604)',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    final days = _duration();
                    if (days == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr(
                              'اختر مدة من 1 إلى 604 يوم.',
                              'Choose 1 to 604 days.',
                            ),
                          ),
                        ),
                      );
                      return;
                    }
                    final saved = await _mutate(() => _store.start(days));
                    if (mounted && saved) setState(() => _creating = false);
                  },
            child: Text(tr('ابدأ الختمة', 'Start khatma')),
          ),
        ],
      );
    }
    if (plan == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  'حدّد المدة التي تريد ختم القرآن فيها، وتابع وردك اليومي.',
                  'Choose your completion period and follow your daily reading.',
                ),
                textAlign: TextAlign.center,
                style: _style(17),
              ),
              if (_store.lastPage > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    tr(
                      'آخر موضع محفوظ: صفحة ${_store.lastPage}',
                      'Previously saved position: page ${_store.lastPage}',
                    ),
                    style: _style(12, muted: true),
                  ),
                ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('khatma_start_new'),
                  onPressed: () => setState(() => _creating = true),
                  child: Text(tr('بدء ختمة جديدة', 'Start a new khatma')),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final range = plan.currentWird;
    final first = getPageData(range.firstPage).first;
    final last = getPageData(range.lastPage).last;
    final firstSurah = (first['surah'] as num).toInt(),
        firstAyah = (first['start'] as num).toInt();
    final lastSurah = (last['surah'] as num).toInt(),
        lastAyah = (last['end'] as num).toInt();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Text(
            plan.isComplete
                ? tr(
                    'أتممت الختمة، تقبّل الله منك.',
                    'Khatma completed. May Allah accept it.',
                  )
                : tr(
                    'الورد ${range.number} من ${plan.days}',
                    'Wird ${range.number} of ${plan.days}',
                  ),
            style: _style(17, weight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: LinearProgressIndicator(
            value: plan.completedWards / plan.days,
            color: p.accent,
            backgroundColor: p.toolbar,
          ),
        ),
        if (!plan.isComplete) ...[
          Container(
            color: p.card,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${tr('من', 'From')} ${_name(firstSurah)}: $firstAyah',
                  style: _style(17),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    getVerse(firstSurah, firstAyah),
                    textDirection: TextDirection.rtl,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _style(14, muted: true).copyWith(
                      fontFamily: 'KFGQPC Uthman Taha Naskh',
                      fontFamilyFallback: const [],
                    ),
                  ),
                ),
                Text(
                  '${tr('إلى', 'To')} ${_name(lastSurah)}: $lastAyah',
                  style: _style(17),
                ),
                const SizedBox(height: 12),
                Text(
                  tr(
                    'الصفحات ${range.firstPage}–${range.lastPage}',
                    'Pages ${range.firstPage}–${range.lastPage}',
                  ),
                  style: _style(12, muted: true),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: OutlinedButton.icon(
              onPressed: () => widget.onJump(range.firstPage),
              icon: QooutAyahIcon(color: p.accent, size: 18),
              label: Text(tr('قراءة الورد', 'Read this wird')),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: FilledButton.icon(
              key: const ValueKey('khatma_complete_wird'),
              onPressed: _busy
                  ? null
                  : () => _mutate(_store.completeCurrentWird),
              icon: const Icon(Icons.check_circle_rounded),
              label: Text(tr('أكملت هذا الورد', 'I completed this wird')),
            ),
          ),
          _section(tr('تذكير', 'Reminder')),
          SwitchListTile(
            key: const ValueKey('khatma_reminder'),
            activeTrackColor: p.accent,
            title: Text(tr('الورد اليومي', 'Daily wird'), style: _style(16)),
            subtitle: Text(
              TimeOfDay(
                hour: plan.reminderHour,
                minute: plan.reminderMinute,
              ).format(context),
              style: _style(12, muted: true),
            ),
            value: plan.reminderEnabled,
            onChanged: _busy ? null : _toggleReminder,
          ),
          ListTile(
            title: Text(tr('موعد التذكير', 'Reminder time'), style: _style(14)),
            trailing: Icon(Icons.schedule_rounded, color: p.accent),
            onTap: _busy ? null : _pickReminderTime,
          ),
          ExpansionTile(
            title: Text(tr('جميع الأوراد', 'All awrad'), style: _style(15)),
            children: [
              SizedBox(
                height: 260,
                child: ListView.builder(
                  itemCount: plan.days,
                  itemBuilder: (context, index) {
                    final wird = plan.wird(index);
                    return ListTile(
                      leading: Icon(
                        index < plan.completedWards
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: index < plan.completedWards ? p.accent : p.muted,
                      ),
                      title: Text(
                        tr('الورد ${index + 1}', 'Wird ${index + 1}'),
                        style: _style(14),
                      ),
                      subtitle: Text(
                        '${wird.firstPage}–${wird.lastPage}',
                        style: _style(12, muted: true),
                      ),
                      onTap: () => widget.onJump(wird.firstPage),
                    );
                  },
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: _busy ? null : _delete,
            child: Text(
              tr('حذف الختمة', 'Delete khatma'),
              style: const TextStyle(color: Color(0xFFC04444)),
            ),
          ),
        ] else
          Padding(
            padding: const EdgeInsets.all(24),
            child: FilledButton(
              onPressed: () => setState(() => _creating = true),
              child: Text(tr('بدء ختمة جديدة', 'Start a new khatma')),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            tr(
              'الختمات المكتملة: ${_store.completedKhatmas}',
              'Completed khatmas: ${_store.completedKhatmas}',
            ),
            style: _style(12, muted: true),
          ),
        ),
      ],
    );
  }
}
