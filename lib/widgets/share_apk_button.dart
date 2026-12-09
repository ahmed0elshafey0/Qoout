import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../app_localizations.dart';
import '../app_palette.dart';
import '../qoout_numerals.dart';
import '../quran/ayah_sciences_store.dart';
import '../quran/qcf_page_hashes.dart';
import '../quran/quran_font_download.dart';
import '../tafsir/tafsir_catalog.dart';
import '../tafsir/tafsir_store.dart';

class ShareApkButton extends StatelessWidget {
  const ShareApkButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr('مشاركة قُوت', 'Share Qoout'),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const _ShareQooutPage()),
    ),
    icon: Icon(Icons.share_rounded, color: appPalette.icon),
  );
}

enum _Downloads {
  mushaf('المصحف', 'Mushaf', Icons.menu_book_outlined),
  sounds('أصوات الأذان والتنبيهات', 'Adhan and reminder sounds', Icons.notifications_outlined),
  recitations('التلاوات والمختصر الصوتي', 'Recitations and audio tafsir', Icons.headphones_outlined),
  tafsir('التفاسير المكتوبة', 'Written tafsir', Icons.auto_stories_outlined),
  sciences('علوم الآية', 'Ayah sciences', Icons.school_outlined);

  const _Downloads(this.ar, this.en, this.icon);
  final String ar, en;
  final IconData icon;
}

class _ShareQooutPage extends StatefulWidget {
  const _ShareQooutPage();

  @override
  State<_ShareQooutPage> createState() => _ShareQooutPageState();
}

class _ShareQooutPageState extends State<_ShareQooutPage> {
  static const _transfer = MethodChannel('com.qoout/content_transfer');
  static const _share = MethodChannel('com.qoout/share');

  final _selected = <_Downloads>{};
  Map<String, int>? _bytes;
  bool _busy = false;
  bool _includeApk = true;

  Map<String, Object> get _config => {
    'fonts': qcfPageHashes,
    'fontPackHash': QuranFontDownload.archiveSha256,
    'scienceName': AyahSciencesStore.packFilename,
    'scienceSize': AyahSciencesStore.packSize,
    'scienceHash': AyahSciencesStore.packSha256,
    'tafsir': {for (final edition in tafsirCatalog) edition.id: edition.version},
    'verseCounts': quranVerseCounts,
  };

  @override
  void initState() {
    super.initState();
    _run(_refresh, failure: tr('تعذر قراءة التنزيلات.', 'Could not list downloads.'));
  }

  Future<void> _refresh() async {
    final bytes = await _transfer.invokeMapMethod<String, int>('inventory', _config);
    if (!mounted) return;
    setState(() {
      _bytes = bytes ?? {};
      _selected.removeWhere((kind) => !_bytes!.containsKey(kind.name));
    });
  }

  void _feedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() work, {required String failure}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } on PlatformException catch (error) {
      _feedback(error.code == 'APK_SPLIT' ||
              (error.code == 'APK_SHARE_FAILED' && error.message?.contains('مجزأة') == true)
          ? tr('النسخة المثبتة مجزأة. تقدر تشارك البيانات وحدها.',
              'This installation uses split APKs. You can share the downloads separately.')
          : failure);
    } catch (_) {
      _feedback(failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareApk() => _run(
    () => _share.invokeMethod<void>('shareApk'),
    failure: tr('تعذرت مشاركة التطبيق.', 'Could not share the app.'),
  );

  Future<void> _shareDownloads() => _run(
    () => _transfer.invokeMethod<void>('shareDownloads', {
      ..._config,
      'categories': [for (final kind in _selected) kind.name],
      'includeApk': _includeApk,
      'title': tr('مشاركة قُوت', 'Share Qoout'),
    }),
    failure: tr('تعذر تجهيز الملفات. راجع المساحة المتاحة وحاول تاني.',
        'Could not prepare the files. Check available storage and try again.'),
  );

  Future<void> _importDownloads() => _run(() async {
    final report = await _transfer.invokeMapMethod<String, int>('importDownloads', _config);
    if (report == null) return;
    if (report['mushaf'] == 1) {
      QuranFontDownload.needsRepair.value = false;
      await QuranFontDownload.isInstalled();
    }
    if ((report['imported'] ?? 0) > 0) {
      await tafsirStore.refreshAfterImport();
      await _refresh();
      _feedback(tr('تم استيراد التنزيلات.', 'Downloads imported.'));
    } else {
      _feedback(tr('مفيش تنزيلات جديدة اتضافت من الحزمة.',
          'The pack added no new downloads.'));
    }
  }, failure: tr('تعذر الاستيراد. اختَر حزمة قُوت كاملة ومتوافقة وتأكد من المساحة المتاحة.',
      'Import failed. Select a complete, compatible Qoout pack and check available storage.'));

  String _size(int bytes) {
    final mib = (bytes / (1024 * 1024)).toStringAsFixed(1);
    return [mib, tr('ميجابايت', 'MB')].join(' ');
  }

  Widget _category(_Downloads kind) {
    final count = _bytes?[kind.name];
    return CheckboxListTile(
      secondary: Icon(kind.icon),
      title: Text(tr(kind.ar, kind.en)),
      subtitle: Text(count == null ? tr('غير محمّل', 'Not downloaded') : _size(count)),
      value: _selected.contains(kind),
      onChanged: _busy || count == null ? null : (checked) {
        setState(() {
          if (checked == true) {
            _selected.add(kind);
          } else {
            _selected.remove(kind);
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = _selected.fold(0, (int total, kind) => total + (_bytes?[kind.name] ?? 0));
    final shareLabel = tr('مشاركة المحدد', 'Share selection');
    return Scaffold(
      appBar: AppBar(title: Text(tr('مشاركة قُوت', 'Share Qoout'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_busy) const LinearProgressIndicator(),
          Card(
            child: ListTile(
              leading: const Icon(Icons.android_rounded),
              title: Text(tr('مشاركة التطبيق فقط', 'Share app only')),
              subtitle: Text(tr('ملف التثبيت بالحجم الصغير', 'The small installation file')),
              onTap: _busy ? null : _shareApk,
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_copy_outlined),
                  title: Text(tr('مشاركة البيانات المحمّلة', 'Share downloaded data')),
                  subtitle: Text(tr('اختَر الملفات اللي عاوز تنقلها.', 'Choose the downloads you want to transfer.')),
                ),
                if (_bytes != null)
                  for (final kind in _Downloads.values) _category(kind),
                const Divider(),
                SwitchListTile(
                  title: Text(tr('إرفاق ملف تثبيت التطبيق', 'Include the app installer')),
                  value: _includeApk,
                  onChanged: _busy ? null : (value) => setState(() => _includeApk = value),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: FilledButton.icon(
                    onPressed: _busy || _selected.isEmpty ? null : _shareDownloads,
                    icon: const Icon(Icons.share_rounded),
                    label: Text(size == 0 ? shareLabel : [shareLabel, _size(size)].join(' · ')),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.file_open_outlined),
              title: Text(tr('استيراد ملفات قُوت', 'Import Qoout downloads')),
              subtitle: Text(tr('اختَر حزمة البيانات المستلمة بعد تثبيت قُوت.',
                  'Choose the received data pack after installing Qoout.')),
              onTap: _busy ? null : _importDownloads,
            ),
          ),
          if (_bytes == null && !_busy)
            TextButton(
              onPressed: () => _run(_refresh, failure: tr('تعذر قراءة التنزيلات.', 'Could not list downloads.')),
              child: Text(tr('إعادة المحاولة', 'Retry')),
            ),
        ],
      ),
    );
  }
}
