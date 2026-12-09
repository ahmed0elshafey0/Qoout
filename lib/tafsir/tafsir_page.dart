import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import '../qoout_svg_icons.dart';
import 'package:flutter/services.dart';
import 'package:qcf_quran/qcf_quran.dart';
import '../app_localizations.dart';
import '../quran/qcf_verse_text.dart';
import '../quran/reader_palette.dart';
import '../quran/reader_typography.dart';
import 'tafsir_catalog.dart';
import 'tafsir_downloads_page.dart';
import 'tafsir_store.dart';
import 'tafsir_theme.dart';

class TafsirPage extends StatefulWidget {
  const TafsirPage({super.key, required this.surah, required this.ayah, required this.palette});
  final int surah, ayah;
  final QuranReaderPalette palette;
  @override
  State<TafsirPage> createState() => _TafsirPageState();
}

class _TafsirItem {
  const _TafsirItem(this.edition, this.passage, this.error);
  final TafsirEdition edition;
  final TafsirPassage? passage;
  final Object? error;
}

class _TafsirPageState extends State<TafsirPage> {
  final store = tafsirStore;
  final _scroll = ScrollController();
  late int _verseId;
  int _request = 0;
  String _signature = '';
  bool _reading = true;
  Object? _error;
  List<_TafsirItem> _items = [];
  QuranReaderPalette get p => widget.palette;
  (int, int) get position => tafsirVersePosition(_verseId);
  String _name(int surah) => isEnglish ? getSurahNameEnglish(surah) : getSurahNameArabic(surah);
  @override
  void initState() {
    super.initState();
    _verseId = tafsirVerseId(widget.surah, widget.ayah);
    store.addListener(_storeChanged);
    unawaited(_initialize());
  }
  Future<void> _initialize() async {
    try { await store.load(); if (mounted) await _reload(); }
    catch (error) { if (mounted) setState(() { _error = error; _reading = false; }); }
  }
  void _storeChanged() {
    final signature = store.visible.map((e) => e.id).join('|');
    if (mounted && store.ready && signature != _signature) unawaited(_reload());
  }
  Future<void> _reload() async {
    final serial = ++_request;
    final selected = position;
    final editions = store.visible;
    _signature = editions.map((e) => e.id).join('|');
    setState(() { _reading = true; _error = null; _items = []; });
    final items = await Future.wait(editions.map((e) async {
      try { return _TafsirItem(e, await store.passage(e, selected.$1, selected.$2), null); }
      catch (error) { return _TafsirItem(e, null, error); }
    }));
    if (!mounted || serial != _request) return;
    setState(() { _items = items; _reading = false; });
  }
  void _move(int delta) {
    final next = _verseId + delta;
    if (next < 1 || next > 6236) return;
    _verseId = next;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    unawaited(_reload());
  }
  Future<void> _manage() async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => TafsirDownloadsPage(palette: p)));
    if (mounted) await _reload();
  }
  String _range(TafsirPassage passage) {
    final first = tafsirVersePosition(passage.first), last = tafsirVersePosition(passage.last);
    if (first.$1 == last.$1) return '${_name(first.$1)}: ${quranIndicDigits(first.$2)}–${quranIndicDigits(last.$2)}';
    return '${_name(first.$1)}: ${quranIndicDigits(first.$2)} — ${_name(last.$1)}: ${quranIndicDigits(last.$2)}';
  }
  Future<void> _share(_TafsirItem item) async {
    final passage = item.passage;
    if (passage == null) return;
    final pos = position;
    final text = '${getVerse(pos.$1, pos.$2, verseEndSymbol: true)}\n'
      '${_name(pos.$1)}: ${quranIndicDigits(pos.$2)}\n\n'
      '${item.edition.title}\n${passage.first != passage.last ? '${_range(passage)}\n' : ''}'
      '${passage.text}\n\n${tr('المصدر', 'Source')}: ${item.edition.source}';
    try {
      await const MethodChannel('com.qoout/share').invokeMethod<void>('shareText', {
        'title': tr('مشاركة التفسير', 'Share tafsir'), 'text': text});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('تعذّرت المشاركة. يمكنك تحديد النص ونسخه.', 'Could not share. You can select and copy the text.'))));
      }
    }
  }
  Widget _card(_TafsirItem item) {
    final passage = item.passage;
    return Padding(padding: const EdgeInsets.only(bottom: 28), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsetsDirectional.only(start: 10, end: 2), child: Row(children: [
          Expanded(child: Text(item.edition.title, style: TextStyle(color: p.marker, fontSize: 14))),
          IconButton(tooltip: tr('مشاركة التفسير', 'Share tafsir'),
            onPressed: passage == null ? null : () => _share(item), icon: Icon(Icons.share_rounded, color: p.accent)),
        ])),
        Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(
          color: p.card, borderRadius: BorderRadius.circular(17)),
          child: item.error != null ? Column(children: [
            Text(tr('تعذرت قراءة هذا التفسير.', 'Could not read this tafsir.'), style: TextStyle(color: p.text)),
            TextButton(onPressed: () => unawaited(_reload()), child: Text(tr('إعادة المحاولة', 'Retry'))),
          ]) : passage == null ? Text(tr('لا يوجد شرح لهذه الآية في هذه النسخة.', 'This edition has no commentary for this verse.'),
              style: TextStyle(color: p.muted))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (passage.first != passage.last) Padding(padding: const EdgeInsets.only(bottom: 12),
                child: Text('${tr('شرح مجموعة آيات', 'Commentary for a group of verses')} · ${_range(passage)}',
                  style: TextStyle(color: p.accent, fontSize: 11))),
              QooutSelectableText(passage.text, textDirection: TextDirection.rtl, textAlign: TextAlign.start,
                style: TextStyle(fontFamily: 'KFGQPC Uthman Taha Naskh', fontSize: 19, height: 1.8, color: p.text)),
            ])),
      ]));
  }
  @override
  void dispose() { _request++; store.removeListener(_storeChanged); _scroll.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return TafsirVerseScaffold(
      palette: p,
      verseId: _verseId,
      title: tr('التفسير', 'Tafsir'),
      scroll: _scroll,
      onMove: _move,
      actions: [TextButton(onPressed: _manage, child: Text(tr('تحرير', 'Edit'), style: TextStyle(color: p.accent)))],
      children: [
        if (_error != null) Center(child: TextButton(onPressed: () => unawaited(_initialize()),
          child: Text(tr('تعذر فتح الملفات. إعادة المحاولة', 'Could not open files. Retry'))))
        else if (_reading) LinearProgressIndicator(color: p.accent)
        else if (_items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          QooutIslamIcon('tafsir', color: p.accent, size: 42), const SizedBox(height: 15),
          Text(tr('حمّل تفسيرًا أو فعّل أحد التفاسير المحمّلة ليظهر هنا.',
            'Download a tafsir or enable an installed book to read it here.'), textAlign: TextAlign.center,
            style: TextStyle(color: p.text)),
          const SizedBox(height: 16), FilledButton.icon(onPressed: _manage,
            icon: const Icon(Icons.download_rounded), label: Text(tr('تحميل التفاسير', 'Download tafsirs'))),
        ]))
        else ..._items.map(_card),
      ],
    );
  }
}

/// Shared verse, navigation and reader layout for Tafsir and Ayah Sciences.
class TafsirVerseScaffold extends StatelessWidget {
  const TafsirVerseScaffold({
    super.key,
    required this.palette,
    required this.verseId,
    required this.title,
    required this.scroll,
    required this.onMove,
    required this.children,
    this.actions,
    this.header,
    this.onHorizontalSwipe,
  });

  final QuranReaderPalette palette;
  final int verseId;
  final String title;
  final ScrollController scroll;
  final ValueChanged<int> onMove;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? header;
  final ValueChanged<int>? onHorizontalSwipe;

  @override
  Widget build(BuildContext context) {
    final (surah, ayah) = tafsirVersePosition(verseId);
    final name = isEnglish ? getSurahNameEnglish(surah) : getSurahNameArabic(surah);
    final p = palette;
    final verseList = ListView(
      controller: scroll,
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 20),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 36),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: _TafsirVerse(key: ValueKey(verseId), surah: surah, ayah: ayah, palette: p),
          ),
        ),
        ...children,
      ],
    );
    final swipe = onHorizontalSwipe;
    final verseBody = swipe == null
        ? verseList
        : _ReaderSwipeRegion(onSwipe: swipe, child: verseList);
    return TafsirTheme(
      palette: p,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: tr('إغلاق', 'Close'),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
          title: Text(title),
          actions: actions,
        ),
        bottomNavigationBar: Material(
          color: p.toolbar,
          child: SafeArea(top: false, child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Row(children: [
              IconButton(
                tooltip: tr('الآية السابقة', 'Previous verse'),
                onPressed: verseId == 1 ? null : () => onMove(-1),
                icon: Icon(Icons.arrow_back_rounded, color: verseId == 1 ? p.muted : p.accent),
              ),
              Expanded(child: Text('$name: ${quranIndicDigits(ayah)}',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.text, fontWeight: FontWeight.w700))),
              IconButton(
                tooltip: tr('الآية التالية', 'Next verse'),
                onPressed: verseId == 6236 ? null : () => onMove(1),
                icon: Icon(Icons.arrow_forward_rounded, color: verseId == 6236 ? p.muted : p.accent),
              ),
            ]),
          )),
        ),
        body: header == null
            ? verseBody
            : Column(children: [header!, Expanded(child: verseBody)]),
      ),
    );
  }
}

/// Swipe over the reading area while the section bar keeps its own scrolling.
class _ReaderSwipeRegion extends StatefulWidget {
  const _ReaderSwipeRegion({required this.onSwipe, required this.child});

  final ValueChanged<int> onSwipe;
  final Widget child;

  @override
  State<_ReaderSwipeRegion> createState() => _ReaderSwipeRegionState();
}

class _ReaderSwipeRegionState extends State<_ReaderSwipeRegion> {
  double _distance = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _distance = 0,
      onHorizontalDragUpdate: (details) => _distance += details.delta.dx,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final hasDistance = _distance.abs() >= 48;
        final isFlick = _distance.abs() >= 12 &&
            velocity.abs() >= 350 && velocity.sign == _distance.sign;
        if (!hasDistance && !isFlick) return;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        final forward = rtl ? _distance > 0 : _distance < 0;
        widget.onSwipe(forward ? 1 : -1);
      },
      child: widget.child,
    );
  }
}

class _TafsirVerse extends StatelessWidget {
  const _TafsirVerse({super.key, required this.surah, required this.ayah, required this.palette});
  final int surah, ayah;
  final QuranReaderPalette palette;
  @override
  Widget build(BuildContext context) {
    final family = 'QCF_P${getPageNumber(surah, ayah).toString().padLeft(3, '0')}';
    final verse = reflowQcfVerse(getVerseQCF(surah, ayah, verseEndSymbol: false));
    return QcfVerseText(surah: surah, ayah: ayah, fallbackStyle: TextStyle(color: palette.text, fontSize: 26, height: 1.8), child: Semantics(label: getVerse(surah, ayah, verseEndSymbol: true), excludeSemantics: true,
      child: RichText(textDirection: TextDirection.rtl, textAlign: TextAlign.center,
        text: TextSpan(text: '$verse\u2060',
          style: TextStyle(fontFamily: family, fontSize: 26, height: 1.8, color: palette.text),
          children: [TextSpan(text: getVerseNumberQCF(surah, ayah), style: TextStyle(color: palette.marker))]))));
  }
}
