part of '../dua_library.dart';

class _DuaReaderPage extends StatefulWidget {
  const _DuaReaderPage({
    required this.title,
    required this.items,
    required this.sectionTitles,
    this.initialIndex = 0,
  });

  final String title;
  final List<_DuaItem> items;
  final Map<String, String> sectionTitles;
  final int initialIndex;

  @override
  State<_DuaReaderPage> createState() => _DuaReaderPageState();
}

class _DuaReaderPageState extends State<_DuaReaderPage> {
  static const int _duasPerPage = 2;

  late final PageController _pageController;
  late int _currentPage;

  int get _pageCount => (widget.items.length / _duasPerPage).ceil();
  int get _firstVisibleDuaIndex => _currentPage * _duasPerPage;
  int get _lastVisibleDuaIndex =>
      (_firstVisibleDuaIndex + _duasPerPage)
          .clamp(0, widget.items.length)
          .toInt() -
      1;

  @override
  void initState() {
    super.initState();
    final initialIndex = widget.items.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.items.length - 1).toInt();
    _currentPage = initialIndex ~/ _duasPerPage;
    _pageController = PageController(initialPage: _currentPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _shareText(_DuaItem item, int index) {
    final sectionTitle = widget.sectionTitles[item.sectionId] ?? widget.title;
    final ordinal = isEnglish ? 'Dua ${index + 1}' : 'الدعاء ${index + 1}';
    return '${widget.title}\n$sectionTitle · $ordinal\n\n${item.text}';
  }

  Future<void> _copyDua(int index) async {
    final item = widget.items[index];
    await Clipboard.setData(ClipboardData(text: _shareText(item, index)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('تم نسخ الدعاء', 'Dua copied')),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _shareDua(int index) async {
    try {
      await _duaShareChannel.invokeMethod<void>('shareText', {
        'text': _shareText(widget.items[index], index),
        'title': tr('مشاركة الدعاء', 'Share dua'),
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isEnglish
                ? 'Could not open sharing: ${error.message ?? ''}'
                : 'تعذّرت مشاركة الدعاء: ${error.message ?? ''}',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'المشاركة غير متاحة على هذا الجهاز.',
              'Sharing is not available on this device.',
            ),
          ),
        ),
      );
    }
  }

  Widget _buildDuaCard(BuildContext context, int index, ColorScheme colors) {
    final item = widget.items[index];
    final sectionTitle = widget.sectionTitles[item.sectionId] ?? widget.title;
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.dividerColor.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _DuaMetaChip(
                      label: isEnglish
                          ? 'Dua ${index + 1}'
                          : 'الدعاء ${index + 1}',
                      color: colors.primary,
                    ),
                    _DuaMetaChip(label: sectionTitle, color: appPalette.icon),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('نسخ الدعاء', 'Copy dua'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _copyDua(index),
                icon: Icon(Icons.copy_all_outlined, color: appPalette.icon),
              ),
              IconButton(
                tooltip: tr('مشاركة الدعاء', 'Share dua'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _shareDua(index),
                icon: Icon(Icons.share_outlined, color: appPalette.icon),
              ),
            ],
          ),
          const Divider(height: 18),
          SelectableText(
            item.text,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.justify,
            style: TextStyle(
              color: colors.onSurface,
              height: 2.0,
              fontSize: 21,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (widget.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: Text(
            tr('لا توجد أدعية في هذا الباب.', 'No duas in this chapter.'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _pageCount,
              onPageChanged: (index) => setState(() => _currentPage = index),
              itemBuilder: (context, pageIndex) {
                final firstIndex = pageIndex * _duasPerPage;
                final lastExclusive = (firstIndex + _duasPerPage)
                    .clamp(0, widget.items.length)
                    .toInt();

                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var duaIndex = firstIndex;
                        duaIndex < lastExclusive;
                        duaIndex++
                      ) ...[
                        _buildDuaCard(context, duaIndex, colors),
                        if (duaIndex < lastExclusive - 1)
                          const SizedBox(height: 12),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 3, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: tr('الصفحة السابقة', 'Previous page'),
                    onPressed: _currentPage == 0
                        ? null
                        : () => _pageController.previousPage(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                          ),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: .55,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      '${_firstVisibleDuaIndex + 1}–${_lastVisibleDuaIndex + 1} / ${widget.items.length}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('الصفحة التالية', 'Next page'),
                    onPressed: _currentPage >= _pageCount - 1
                        ? null
                        : () => _pageController.nextPage(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                          ),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DuaMetaChip extends StatelessWidget {
  const _DuaMetaChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 220),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
    ),
  );
}

class _DuaSearchResultTile extends StatelessWidget {
  const _DuaSearchResultTile({
    required this.item,
    required this.sectionTitle,
    required this.onTap,
  });

  final _DuaItem item;
  final String sectionTitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: .35),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                sectionTitle,
                style: TextStyle(
                  color: appPalette.icon,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                item.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 16,
                  height: 1.8,
                ),
              ),
              const SizedBox(height: 5),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Icon(
                  isEnglish
                      ? Icons.chevron_right_rounded
                      : Icons.chevron_left_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
