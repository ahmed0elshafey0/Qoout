import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import '../qoout_svg_icons.dart';
import 'package:flutter/services.dart';
import '../app_localizations.dart';
import '../quran/reader_palette.dart';
import 'tafsir_catalog.dart';
import 'tafsir_store.dart';
import 'tafsir_theme.dart';

class TafsirDownloadsPage extends StatefulWidget {
  const TafsirDownloadsPage({super.key, required this.palette, this.store});
  final QuranReaderPalette palette;
  final TafsirStore? store;
  @override
  State<TafsirDownloadsPage> createState() => _TafsirDownloadsPageState();
}

class _TafsirDownloadsPageState extends State<TafsirDownloadsPage> {
  late final store = widget.store ?? tafsirStore;
  QuranReaderPalette get p => widget.palette;
  @override
  void initState() { super.initState(); unawaited(_run(store.load)); }
  Future<void> _run(Future<void> Function() action) async {
    try { await action(); }
    catch (error) {
      if (!mounted || error is TafsirFailure && error.code == 'cancelled') return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tafsirError(error))));
    }
  }
  Future<void> _delete(TafsirEdition e) async {
    final yes = await showDialog<bool>(context: context, builder: (context) => TafsirTheme(
      palette: p, child: AlertDialog(title: Text(tr('حذف التفسير؟', 'Delete tafsir?')),
      content: Text(e.title), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('حذف', 'Delete'))),
      ])));
    if (yes == true) await _run(() => store.delete(e));
  }
  Future<void> _source(TafsirEdition e) async {
    await showDialog<void>(context: context, builder: (context) => TafsirTheme(palette: p,
      child: AlertDialog(title: Text(e.title), content: SingleChildScrollView(child: SelectableText(
        '${e.author}\n\n${tr('المصدر: مكتبة QUL', 'Source: Quranic Universal Library (QUL)')}\n${e.source}\n\n'
        '${tr('نسخة البيانات', 'Data version')}: ${e.version}\n'
        '${tr('التوزيع: نسخة مؤرخة من spa5k/tafsir_api، مع إبقاء النص كما ورد في المصدر.', 'Distribution: pinned spa5k/tafsir_api data; source text is preserved.')}')),
      actions: [TextButton(onPressed: () async {
        await Clipboard.setData(ClipboardData(text: e.source));
        if (context.mounted) Navigator.pop(context);
      }, child: Text(tr('نسخ رابط المصدر', 'Copy source link'))),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('إغلاق', 'Close')))])));
  }

  Widget _card(TafsirEdition e, int index) {
    final installed = store.isInstalled(e.id);
    final job = store.transfer?.edition.id == e.id ? store.transfer : null;
    return Card(key: ValueKey('tafsir_${e.id}'), margin: const EdgeInsets.fromLTRB(16, 5, 16, 9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          QooutIslamIcon('tafsir', color: p.accent, size: 24),
          const SizedBox(width: 8),
          Expanded(child: Text(e.title, style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w700))),
          IconButton(tooltip: tr('المصدر', 'Source'), onPressed: () => _source(e), icon: Icon(Icons.info_outline, color: p.accent)),
          ReorderableDragStartListener(index: index, child: Padding(padding: const EdgeInsets.all(8),
            child: Icon(Icons.drag_handle_rounded, color: p.muted))),
        ]),
        Text(e.author, style: TextStyle(color: p.muted, fontSize: 12)),
        const SizedBox(height: 7), Text(e.description, style: TextStyle(color: p.text, fontSize: 13)),
        const SizedBox(height: 8),
        Text('${tr('حجم البيانات', 'Data size')}: ${tafsirBytes(e.bytes)} · ${e.version}', style: TextStyle(color: p.muted, fontSize: 11)),
        if (installed) ...[
          Row(children: [Icon(Icons.check_circle_rounded, color: p.accent, size: 18), const SizedBox(width: 6),
            Text(tr('تم التحميل · متاح دون إنترنت', 'Downloaded · Available offline'), style: TextStyle(color: p.accent, fontSize: 12))]),
          SwitchListTile.adaptive(contentPadding: EdgeInsets.zero,
            title: Text(tr('إظهاره في صفحة التفسير', 'Show on the tafsir page'), style: TextStyle(color: p.text, fontSize: 13)),
            activeTrackColor: p.accent, value: store.isVisible(e.id),
            onChanged: (v) => _run(() => store.setVisible(e.id, v))),
          Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(
            onPressed: () => _delete(e), icon: Icon(Icons.delete_outline_rounded, color: p.accent, size: 18),
            label: Text(tr('حذف التحميل', 'Delete download')))),
        ] else if (job != null) ...[
          const SizedBox(height: 12), LinearProgressIndicator(value: job.progress, color: p.accent,
            backgroundColor: p.accent.withValues(alpha: .15)),
          const SizedBox(height: 7),
          Text(job.installing ? tr('جارٍ تجهيز القراءة دون إنترنت…', 'Preparing offline reading…') :
            '${(job.progress * 100).toStringAsFixed(0)}% · ${job.chapters}/114 · ${tafsirBytes(job.bytesPerSecond)}/s',
            style: TextStyle(color: p.text, fontSize: 12)),
          TextButton.icon(onPressed: job.installing || job.cancelling ? null : store.cancelDownload,
            icon: const Icon(Icons.pause_rounded),
            label: Text(job.cancelling ? tr('جارٍ الإيقاف…', 'Stopping…') : tr('إيقاف والاحتفاظ بما اكتمل', 'Stop and keep completed chapters'))),
        ] else Padding(padding: const EdgeInsets.only(top: 10), child: FilledButton.icon(
          onPressed: !store.ready || store.transfer != null ? null : () => _run(() => store.download(e)),
          icon: const Icon(Icons.download_rounded), label: Text(store.hasPartial(e.id) ? tr('استكمال التحميل', 'Resume download') : tr('تحميل', 'Download')))),
        if (!installed && job == null && store.hasPartial(e.id)) Align(
          alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(
            onPressed: () => _delete(e), icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(tr('حذف التحميل الجزئي', 'Delete partial download')))),
      ])));
  }

  @override
  Widget build(BuildContext context) => TafsirTheme(palette: p, child: Scaffold(
    appBar: AppBar(title: Text(tr('تحميل وإدارة التفاسير', 'Download and manage tafsirs'))),
    body: AnimatedBuilder(animation: store, builder: (context, _) {
      final books = store.ordered;
      return Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 8), child: Text(
          tr('حمّل التفسير مرة واحدة لقراءته دون إنترنت. فعّل ما تريد عرضه، واسحب المقبض لترتيبه.',
            'Download once to read offline. Enable the books you want to see and drag the handle to reorder.'),
          style: TextStyle(color: p.muted, fontSize: 12))),
        if (store.loadError != null) TextButton(onPressed: () => _run(store.load), child: Text(tr('إعادة المحاولة', 'Retry'))),
        Expanded(child: ReorderableListView.builder(buildDefaultDragHandles: false,
          itemCount: books.length, itemBuilder: (context, index) => _card(books[index], index),
          onReorder: (a, b) => _run(() => store.reorder(a, b)))),
      ]);
    }),
  ));
}
