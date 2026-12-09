part of '../quran_home_page.dart';

extension _AyahSciencesMenu on _QuranReaderPageState {
  Future<void> _showAyahSciences(
    int surah, int ayah, List<AyahScience> sections,
  ) async {
    final pageBg = _palette.background;
    final textColor = _theme.verseTextColor;
    final accent = _readerChromeAccent;
    final selected = await showModalBottomSheet<AyahScience>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: pageBg,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            surface: pageBg,
            onSurface: textColor,
          ),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: textColor.withValues(alpha: .22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr('علوم الآية', 'Ayah sciences'),
                    style: TextStyle(
                      color: textColor,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text('${_surahName(surah)}: $ayah'),
                  const SizedBox(height: 8),
                  for (final section in sections)
                    _VerseMenuTile(
                      icon: Icons.menu_book_outlined,
                      islamIcon: section.icon,
                      iconColor: accent,
                      title: tr(section.arabic, section.english),
                      onTap: () => Navigator.pop(sheetContext, section),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _AyahSciencePage(
          section: selected,
          initialSections: sections,
          surah: surah,
          ayah: ayah,
          palette: _palette,
        ),
      ),
    );
  }
}

class _AyahSciencePage extends StatefulWidget {
  const _AyahSciencePage({
    required this.section,
    required this.initialSections,
    required this.surah,
    required this.ayah,
    required this.palette,
  });

  final AyahScience section;
  final List<AyahScience> initialSections;
  final int surah, ayah;
  final QuranReaderPalette palette;

  @override
  State<_AyahSciencePage> createState() => _AyahSciencePageState();
}

typedef _AyahScienceResult = ({bool available, AyahSciencePassage? passage});

class _AyahSciencePageState extends State<_AyahSciencePage> {
  final _scroll = ScrollController();
  late int _verseId;
  late AyahScience _section;
  late Future<List<AyahScience>> _sections;
  late Future<_AyahScienceResult> _passage;

  @override
  void initState() {
    super.initState();
    _verseId = tafsirVerseId(widget.surah, widget.ayah);
    _section = widget.section;
    _sections = Future.value(widget.initialSections);
    _passage = _read(_section, _verseId, _sections);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<_AyahScienceResult> _read(
    AyahScience section,
    int verseId,
    Future<List<AyahScience>> sections, {
    bool download = false,
  }) async {
    if (!(await sections).contains(section)) {
      return (available: false, passage: null);
    }
    if (download) await AyahSciencesStore.download();
    final (surah, ayah) = tafsirVersePosition(verseId);
    final passage = await AyahSciencesStore.read(section, surah, ayah);
    return (available: true, passage: passage);
  }

  void _selectSection(AyahScience section) {
    if (section == _section) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _section = section;
      _passage = _read(section, _verseId, _sections);
    });
  }

  Future<void> _swipeSection(int delta) async {
    final verseId = _verseId;
    final selected = _section;
    final available = await _sections.catchError((Object _) => <AyahScience>[]);
    if (!mounted || verseId != _verseId || selected != _section) return;
    final index = AyahScience.values.indexOf(selected);
    for (var i = index + delta; i >= 0 && i < AyahScience.values.length; i += delta) {
      final section = AyahScience.values[i];
      if (available.contains(section)) {
        _selectSection(section);
        return;
      }
    }
  }

  void _move(int delta) {
    final next = _verseId + delta;
    if (next < 1 || next > 6236) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    final (surah, ayah) = tafsirVersePosition(next);
    setState(() {
      _verseId = next;
      _sections = AyahSciencesStore.availableFor(surah, ayah);
      _passage = _read(_section, next, _sections);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return TafsirVerseScaffold(
      palette: p,
      verseId: _verseId,
      title: tr(_section.arabic, _section.english),
      scroll: _scroll,
      onMove: _move,
      onHorizontalSwipe: _swipeSection,
      header: FutureBuilder<List<AyahScience>>(
        future: _sections,
        initialData: widget.initialSections,
        builder: (context, snapshot) {
          final available = snapshot.data ?? const <AyahScience>[];
          return _AyahScienceSectionBar(
            sections: [
              for (final section in AyahScience.values)
                if (section == _section || available.contains(section))
                  section,
            ],
            selected: _section,
            onSelected: _selectSection,
            palette: p,
          );
        },
      ),
      children: [
        FutureBuilder<_AyahScienceResult>(
          future: _passage,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return LinearProgressIndicator(color: p.accent);
            }
            final passage = snapshot.data?.passage;
            if (passage == null) {
              if (snapshot.data?.available == false) {
                return Text(
                  tr('لا يوجد محتوى لهذه الآية في هذا القسم.', 'This section has no content for this verse.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted),
                );
              }
              final failed = snapshot.hasError;
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text(
                    failed
                        ? tr('تعذر فتح حزمة علوم الآية.', 'Could not open the ayah sciences pack.')
                        : tr('نزّل حزمة علوم الآية للقراءة بدون إنترنت.', 'Download the ayah sciences pack to read offline.'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => setState(() {
                      final (surah, ayah) = tafsirVersePosition(_verseId);
                      _sections = AyahSciencesStore.availableFor(surah, ayah);
                      _passage = _read(
                        _section, _verseId, _sections, download: true,
                      );
                    }),
                    icon: const Icon(Icons.download_rounded),
                    label: Text(failed ? tr('إعادة المحاولة', 'Retry') : tr('تنزيل الحزمة', 'Download pack')),
                  ),
                ]),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10, end: 2, bottom: 10),
                  child: Text(passage.source,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: p.marker, fontSize: 14)),
                ),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: QooutSelectableText(
                    passage.text,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'KFGQPC Uthman Taha Naskh',
                      fontSize: 19, height: 1.8, color: p.text,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _section == AyahScience.tajweed
                      ? 'cpfair/quran-tajweed · CC BY 4.0 · Tanzil Project'
                      : 'الموسوعة القرآنية · quranpedia.net · ${passage.version}',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AyahScienceSectionBar extends StatefulWidget {
  const _AyahScienceSectionBar({
    required this.sections,
    required this.selected,
    required this.onSelected,
    required this.palette,
  });

  final List<AyahScience> sections;
  final AyahScience selected;
  final ValueChanged<AyahScience> onSelected;
  final QuranReaderPalette palette;

  @override
  State<_AyahScienceSectionBar> createState() => _AyahScienceSectionBarState();
}

class _AyahScienceSectionBarState extends State<_AyahScienceSectionBar> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _revealSelection();
  }

  @override
  void didUpdateWidget(_AyahScienceSectionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.sections.indexOf(oldWidget.selected) !=
            widget.sections.indexOf(widget.selected)) {
      _revealSelection();
    }
  }

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chipContext = _selectedKey.currentContext;
      if (!mounted || chipContext == null) return;
      unawaited(Scrollable.ensureVisible(
        chipContext,
        alignment: .5,
        duration: const Duration(milliseconds: 180),
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: p.toolbar,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final section in widget.sections)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          key: section == widget.selected ? _selectedKey : null,
                          selected: section == widget.selected,
                          onSelected: (_) => widget.onSelected(section),
                          showCheckmark: false,
                          label: Text(tr(section.arabic, section.english)),
                          labelStyle: TextStyle(
                            color: p.text,
                            fontWeight: section == widget.selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                          backgroundColor: p.card,
                          selectedColor: Color.alphaBlend(
                            p.accent.withValues(alpha: .22), p.card,
                          ),
                          side: BorderSide(
                            color: section == widget.selected
                                ? p.accent
                                : p.text.withValues(alpha: .18),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
