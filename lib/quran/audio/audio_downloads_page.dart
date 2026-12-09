import 'package:flutter/material.dart' hide Text;
import '../../qoout_numerals.dart';
import 'package:qcf_quran/qcf_quran.dart';
import '../../app_localizations.dart';
import '../reader_palette.dart';
import 'audio_catalog.dart';
import 'audio_downloads.dart';
import 'audio_engine.dart';
import 'audio_models.dart';

class QuranAudioDownloadsPage extends StatefulWidget {
  const QuranAudioDownloadsPage({super.key, required this.palette, this.onOpenSurah});
  final QuranReaderPalette palette;
  final ValueChanged<int>? onOpenSurah;
  @override
  State<QuranAudioDownloadsPage> createState() => _DownloadsState();
}

class _DownloadsState extends State<QuranAudioDownloadsPage> {
  List<Map<String, dynamic>> items = [];
  String query = '';
  bool opening = false;
  bool loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await QuranAudioDownloads.channel
          .invokeListMethod<dynamic>('list');
      if (mounted) {
        setState(() {
          items = (result ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          error = null;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = tr('تعذر قراءة التنزيلات', 'Unable to read downloads');
          loading = false;
        });
      }
    }
  }

  Future<void> remove(Map<String, dynamic> item) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: widget.palette.card,
        titleTextStyle: TextStyle(
          color: widget.palette.text,
          fontSize: 19,
          fontWeight: FontWeight.bold,
        ),
        title: Text(tr('حذف التلاوة المحملة؟', 'Delete downloaded recording?')),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: widget.palette.accent),
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: widget.palette.accent),
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      final controller = QuranAudioController.instance;
      if (controller.active &&
          controller.reciter.id == item['reader'] &&
          controller.current?.surah == item['surah']) {
        await controller.close();
      }
      await QuranAudioDownloads.channel.invokeMethod<void>('delete', {
        'reader': item['reader'],
        'surah': item['surah'],
      });
      await load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('تعذر حذف الملف', 'Unable to delete file')),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final groups = <Widget>[];
    for (final reader in quranReciters) {
      final rows = items
          .where(
            (e) =>
                e['reader'] == reader.id &&
                ('${reader.label} ${getSurahNameArabic(e['surah'] as int)} ${e['surah']}')
                    .contains(query.trim()),
          )
          .toList();
      if (rows.isEmpty) continue;
      groups.add(
        Card(
          elevation: 0,
          color: p.card,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: p.accent.withValues(alpha: .12)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: PageStorageKey(reader.id),
            initiallyExpanded: false,
            leading: CircleAvatar(
              backgroundColor: p.accent.withValues(alpha: .10),
              child: Icon(Icons.headphones_rounded, color: p.accent),
            ),
            subtitle: Text(
              '${rows.length} ${tr('سورة محملة', 'downloaded surahs')} · ${(rows.fold<num>(0, (sum, row) => sum + (row['bytes'] as num)) / 1048576).toStringAsFixed(1)} MB',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            iconColor: p.accent,
            collapsedIconColor: p.accent,
            title: Text(reader.label, style: TextStyle(color: p.text)),
            children: [
              for (final row in rows)
                ListTile(
                  onTap: () async {
                    if (opening) return;
                    opening = true;
                    try {
                      final surah = row['surah'] as int;
                      await QuranAudioController.instance.selectDownloaded(reader, AudioVerse(surah, 1));
                      if (!context.mounted) return;
                      final openSurah = widget.onOpenSurah;
                      Navigator.pop(context);
                      openSurah?.call(surah);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تعذر اختيار التلاوة، أعد المحاولة')));
                      }
                    } finally { opening = false; }
                  },
                  contentPadding: const EdgeInsetsDirectional.fromSTEB(
                    20,
                    3,
                    12,
                    3,
                  ),
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: p.background,
                    child: Text(
                      '${row['surah']}',
                      style: TextStyle(color: p.accent, fontSize: 12),
                    ),
                  ),
                  title: Text(
                    getSurahNameArabic(row['surah'] as int),
                    style: TextStyle(color: p.text),
                  ),
                  subtitle: Text(
                    '${((row['bytes'] as num) / 1048576).toStringAsFixed(1)} MB',
                    style: TextStyle(color: p.muted),
                  ),
                  trailing: IconButton(
                    icon: Icon(Icons.delete_outline, color: p.accent),
                    onPressed: () => remove(row),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: p.accent,
          surface: p.card,
          onSurface: p.text,
        ),
        dividerColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: p.toolbar,
          foregroundColor: p.accent,
          title: Text(tr('التلاوات المحملة', 'Downloaded recitations')),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: p.toolbar,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Icon(Icons.download_done_rounded, color: p.accent, size: 32),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('مكتبة التلاوات', 'Your recitation library'),
                          style: TextStyle(
                            color: p.text,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${items.length} ${tr('سورة', 'surahs')} · ${(items.fold<num>(0, (sum, row) => sum + (row['bytes'] as num)) / 1048576).toStringAsFixed(1)} MB',
                          style: TextStyle(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                style: TextStyle(color: p.text),
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: p.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                  hintStyle: TextStyle(color: p.muted),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  hintText: tr(
                    'بحث بالسورة أو القارئ',
                    'Search surah or reciter',
                  ),
                  prefixIcon: Icon(Icons.search, color: p.accent),
                ),
              ),
            ),
            Expanded(
              child: loading
                  ? Center(child: CircularProgressIndicator(color: p.accent))
                  : error != null
                  ? Center(
                      child: TextButton(onPressed: load, child: Text(error!)),
                    )
                  : groups.isEmpty
                  ? Center(
                      child: Text(
                        tr(
                          'لا توجد تلاوات محملة مطابقة',
                          'No matching downloaded recordings',
                        ),
                        style: TextStyle(color: p.muted),
                      ),
                    )
                  : RefreshIndicator(
                      color: p.accent,
                      onRefresh: load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 24),
                        children: groups,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
