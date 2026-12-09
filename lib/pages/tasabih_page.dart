import '../app_palette.dart';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import 'package:flutter/services.dart';

import '../app_localizations.dart';
import '../data/tasabih.dart';
import '../fast_page_route.dart';
import '../tasbih_counter_store.dart';
import '../tasbih_progress.dart';
import '../widgets/dhikr_counter.dart';
import '../widgets/dhikr_reader_layout.dart';

class TasabihPage extends StatefulWidget {
  const TasabihPage({super.key});

  @override
  State<TasabihPage> createState() => _TasabihPageState();
}

class _TasabihPageState extends State<TasabihPage> {
  late Future<void> _loading = TasbihCounterStore.instance.load();

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<TasbihEntry>>{};
    for (final entry in propheticTasabih) {
      groups.putIfAbsent(isEnglish ? entry.categoryEn : entry.categoryAr, () => []).add(entry);
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('تسابيح', 'Tasbih'))),
      body: FutureBuilder<void>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: TextButton(
              onPressed: () => setState(() => _loading = TasbihCounterStore.instance.load()),
              child: Text(tr('تعذر تحميل العداد، حاول مجددًا', 'Could not load the counter. Retry')),
            ));
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              const _TasbihTotalCard(),
              const SizedBox(height: 15),
              Text(
                tr('اختر تسبيحًا وابدأ جلسة جديدة', 'Choose a remembrance and start a new session'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              Text(
                tr('أذكار ثابتة في الصحيحين، مع مصدر كل ذكر. العدّ مفتوح دون حد.',
                    'Authentic remembrances from Bukhari and Muslim, each with its reference. Count without a limit.'),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.6, fontSize: 12),
              ),
              for (final group in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 9),
                  child: Text(group.key, style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  )),
                ),
                for (final entry in group.value)
                  Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                      side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .45)),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
                      leading: const Icon(Icons.fingerprint_rounded),
                      title: Text(isEnglish ? entry.titleEn : entry.titleAr,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(isEnglish ? entry.sourceEn : entry.sourceAr,
                            style: const TextStyle(fontSize: 11)),
                      ),
                      trailing: Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(FastPageRoute(
                        builder: (_) => TasbihSessionPage(entry: entry),
                      )),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class TasbihSessionPage extends StatefulWidget {
  const TasbihSessionPage({super.key, required this.entry});
  final TasbihEntry entry;

  @override
  State<TasbihSessionPage> createState() => _TasbihSessionPageState();
}

class _TasbihSessionPageState extends State<TasbihSessionPage> {
  BigInt _session = BigInt.zero;
  bool _ready = false;
  bool _loadFailed = false;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      await TasbihCounterStore.instance.load();
      if (mounted) setState(() { _ready = true; _loadFailed = false; });
    } catch (_) { if (mounted) setState(() => _loadFailed = true); }
  }
  Future<void> _increment() async {
    if (!_ready) return;
    setState(() => _session += BigInt.one);
    try { await TasbihCounterStore.instance.increment(widget.entry.id); }
    catch (_) { if (mounted) _showCounterError(context); }
  }
  Future<void> _showDetails() => showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
    title: Text(tr('الفضل والمصدر', 'Virtue and reference')),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(isEnglish ? widget.entry.noteEn : widget.entry.noteAr, style: const TextStyle(height: 1.8)),
        const SizedBox(height: 14),
        Text(isEnglish ? widget.entry.sourceEn : widget.entry.sourceAr),
      ])),
    actions: [
      TextButton(onPressed: () async {
        await Clipboard.setData(ClipboardData(text: '${widget.entry.sourceAr}\n${widget.entry.sourceUrl}'));
        if (dialogContext.mounted) Navigator.pop(dialogContext);
      }, child: Text(tr('نسخ المصدر', 'Copy reference'))),
      TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('إغلاق', 'Close'))),
    ],
  ));
  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(isEnglish ? entry.titleEn : entry.titleAr,
        maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        actions: [IconButton(tooltip: tr('الفضل والمصدر', 'Virtue and reference'),
          onPressed: _showDetails, icon: const Icon(Icons.info_outline_rounded))]),
      body: !_ready ? Center(child: _loadFailed
          ? TextButton(onPressed: _load, child: Text(tr('إعادة المحاولة', 'Retry')))
          : const CircularProgressIndicator())
        : DhikrReaderLayout(
          header: ConstrainedBox(constraints: const BoxConstraints(minHeight: 80),
            child: _TasbihTotalCard(entry: entry, compact: true)),
          text: entry.text,
          counterBuilder: (context, size) => DhikrCounter(
            key: const ValueKey('tasbih_session_ring'),
            count: _session.toString(), target: nextTasbihMilestone(_session).toString(),
            progress: tasbihMilestoneProgress(_session), ringSize: size,
            isDark: dark, isEnglish: isEnglish, countColor: colors.onSurface,
            onTap: _increment, tapKey: const ValueKey('tasbih_increment'),
            countTextKey: const ValueKey('tasbih_session_count'),
          ),
          note: Text(isEnglish ? entry.sourceEn : entry.sourceAr, textAlign: TextAlign.center,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10.5)),
          controls: Directionality(textDirection: TextDirection.rtl, child: Row(children: [
            IconButton.filledTonal(key: const ValueKey('tasbih_reset_session'),
              tooltip: tr('تصفير الجلسة فقط', 'Reset this session only'),
              onPressed: _session == BigInt.zero ? null : () => setState(() => _session = BigInt.zero),
              constraints: const BoxConstraints.tightFor(width: 44, height: 44), padding: EdgeInsets.zero,
              style: IconButton.styleFrom(backgroundColor: dark ? appPalette.tone(Color(0xFF26372E)) : const Color(0xFFF0F2F0),
                foregroundColor: colors.onSurfaceVariant), icon: const Icon(Icons.restart_alt_rounded, size: 21)),
            const SizedBox(width: 16),
            Expanded(child: TextButton.icon(onPressed: _showDetails,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              icon: const Icon(Icons.info_outline_rounded, size: 20),
              label: Text(tr('الفضل والمصدر', 'Virtue and reference'), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)))),
            const SizedBox(width: 12),
            Expanded(child: TextButton.icon(onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              icon: const Icon(Icons.view_list_rounded, size: 20),
              label: Text(tr('جميع التسابيح', 'All Tasabih'), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)))),
          ])),
        ),
    );
  }
}

class _TasbihTotalCard extends StatelessWidget {
  const _TasbihTotalCard({this.entry, this.compact = false});
  final TasbihEntry? entry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 17, vertical: compact ? 8 : 15),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .42),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.primary.withValues(alpha: .22)),
      ),
      child: Row(children: [
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(entry == null ? tr('إجمالي تسبيحاتك على التطبيق', 'Your lifetime Tasabih total')
              : tr('إجمالي هذا التسبيح', 'This remembrance total'), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 11 : 12, fontWeight: FontWeight.w700)),
          SizedBox(height: compact ? 4 : 7),
          AnimatedBuilder(
            animation: TasbihCounterStore.instance,
            builder: (context, _) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text((entry == null ? TasbihCounterStore.instance.total : TasbihCounterStore.instance.totalFor(entry!.id)).toString(),
                  key: const ValueKey('tasbih_total_count'), textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: compact ? 28 : 31, fontWeight: FontWeight.w900, color: colors.primary)),
            ),
          ),
        ])),
        const SizedBox(width: 12),
        IconButton.outlined(
          key: const ValueKey('tasbih_reset_total'),
          onPressed: () => _confirmTotalReset(context, entry: entry),
          tooltip: entry == null ? tr('تصفير الإجمالي', 'Reset lifetime total') : tr('تصفير إجمالي هذا التسبيح', 'Reset this remembrance total'),
          icon: const Icon(Icons.restart_alt_rounded),
        ),
      ]),
    );
  }
}

Future<void> _confirmTotalReset(BuildContext context, {TasbihEntry? entry}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(entry == null ? tr('تصفير إجمالي التسابيح؟', 'Reset lifetime Tasabih total?') : tr('تصفير إجمالي هذا التسبيح؟', 'Reset this remembrance total?')),
      content: Text(entry == null ? tr('ستُصفّر جميع إجماليات التسابيح المحفوظة.', 'All saved remembrance totals will reset.')
          : tr('سيُصفّر إجمالي هذا التسبيح ويُحدّث المجموع العام، دون تغيير عداد الجلسة.', 'This remembrance total resets and the aggregate updates; this session stays unchanged.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(tr('تصفير', 'Reset'))),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    if (entry == null) { await TasbihCounterStore.instance.resetTotal(); }
    else { await TasbihCounterStore.instance.resetEntry(entry.id); }
  } catch (_) {
    if (context.mounted) _showCounterError(context);
  }
}

void _showCounterError(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
    tr('تعذر حفظ إجمالي التسابيح. تحقق من المساحة المتاحة.', 'Could not save your total. Check available storage.'),
  )));
}
