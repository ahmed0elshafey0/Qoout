import 'app_palette.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'fast_page_route.dart';
import 'package:flutter/services.dart';

import 'app_localizations.dart';

const Color _duaAccent = Color(0xFF846D4A);
Color get _duaGreen => appPalette.tone(Color(0xFF166A46));
const String _duasAsset = 'assets/duas/duas.json';
const MethodChannel _duaShareChannel = MethodChannel('com.qoout/share');

/// Shortcut matching the Hadith Library tile style on the home screen.
class DuaLibraryShortcut extends StatelessWidget {
  const DuaLibraryShortcut({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;

    return InkWell(
      onTap: () => Navigator.of(
        context,
      ).push(FastPageRoute<void>(builder: (_) => const DuaLibraryPage())),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: theme.dividerColor.withValues(alpha: .45),
            width: .7,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: isDark
                    ? appPalette.tone(Color(0xFF263C30))
                    : const Color(0xFFE9F2EC),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.volunteer_activism_outlined,
                color: appPalette.icon,
                size: 25,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('الأدعية', 'Duas'),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: colors.onSurface,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('تصفّح الأدعية حسب الأبواب وابحث عن دعاء'),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isEnglish
                  ? Icons.chevron_right_rounded
                  : Icons.chevron_left_rounded,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class DuaLibraryPage extends StatefulWidget {
  const DuaLibraryPage({super.key});

  @override
  State<DuaLibraryPage> createState() => _DuaLibraryPageState();
}

class _DuaLibraryPageState extends State<DuaLibraryPage> {
  final TextEditingController _searchController = TextEditingController();
  late Future<_DuaLibraryData> _dataFuture;
  String _selectedSectionId = 'all';
  bool _requireAllWords = false;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<_DuaLibraryData> _loadData() async {
    final jsonString = await rootBundle.loadString(_duasAsset);
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    return _DuaLibraryData.fromJson(decoded);
  }

  void _retry() => setState(() => _dataFuture = _loadData());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('الأدعية', 'Duas'),
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<_DuaLibraryData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: CircularProgressIndicator(color: appPalette.icon),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _DuaLoadError(onRetry: _retry);
          }

          final data = snapshot.data!;
          final query = _normalizeArabic(_searchController.text);
          final hasQuery = query.isNotEmpty;
          final scopedItems = _selectedSectionId == 'all'
              ? data.items
              : data.items
                    .where((item) => item.sectionId == _selectedSectionId)
                    .toList(growable: false);
          final searchResults = hasQuery
              ? _searchDuas(scopedItems, query, _requireAllWords)
              : const <_DuaItem>[];

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        gradient: LinearGradient(
                          colors: [
                            appPalette.tone(Color(0xFF3E5646)),
                            appPalette.tone(Color(0xFF166A46)),
                          ],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('مَنْ يَدْعُونِي؟'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            tr(
                              'أدعية شاملة جامعة من الكتاب والسنة وآثار السلف',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              height: 1.7,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isEnglish
                                ? '${data.sections.length} chapters · ${data.items.length} duas'
                                : '${data.sections.length} بابًا · ${data.items.length} دعاءً',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .86),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _searchController,
                      textDirection: isEnglish
                          ? TextDirection.ltr
                          : TextDirection.rtl,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: tr('ابحث عن دعاء أو كلمة منه...'),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: appPalette.icon,
                        ),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: tr('مسح البحث'),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(
                            color: theme.dividerColor.withValues(alpha: .4),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide(
                            color: appPalette.icon,
                            width: 1.3,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedSectionId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: tr('تصفية حسب الباب'),
                              prefixIcon: Icon(
                                Icons.filter_list_rounded,
                                color: appPalette.icon,
                              ),
                              filled: true,
                              fillColor: theme.colorScheme.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'all',
                                child: Text(tr('كل الأبواب')),
                              ),
                              ...data.sections.map(
                                (section) => DropdownMenuItem(
                                  value: section.id,
                                  child: Text(
                                    tr(section.title),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _selectedSectionId = value ?? 'all',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (hasQuery) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(tr('أي كلمة')),
                              selected: !_requireAllWords,
                              selectedColor: _duaGreen.withValues(alpha: .15),
                              onSelected: (_) =>
                                  setState(() => _requireAllWords = false),
                            ),
                            ChoiceChip(
                              label: Text(tr('كل الكلمات')),
                              selected: _requireAllWords,
                              selectedColor: _duaGreen.withValues(alpha: .15),
                              onSelected: (_) =>
                                  setState(() => _requireAllWords = true),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: hasQuery
                    ? _buildSearchResults(searchResults, data)
                    : _buildSections(data),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSections(_DuaLibraryData data) {
    final sections = _selectedSectionId == 'all'
        ? data.sections
        : data.sections
              .where((section) => section.id == _selectedSectionId)
              .toList(growable: false);

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: sections.length,
      separatorBuilder: (_, __) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final section = sections[index];
        return _DuaSectionTile(
          index: data.sections.indexOf(section) + 1,
          section: section,
          itemCount: section.items.length,
          onTap: () => Navigator.of(context).push(
            FastPageRoute<void>(
              builder: (_) => _DuaReaderPage(
                title: tr(section.title),
                items: section.items,
                sectionTitles: {section.id: tr(section.title)},
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchResults(List<_DuaItem> results, _DuaLibraryData data) {
    if (results.isEmpty) {
      return const _NoDuaResults();
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount: results.length,
      itemBuilder: (context, index) {
        final item = results[index];
        final section = data.sectionById[item.sectionId];
        return _DuaSearchResultTile(
          item: item,
          sectionTitle: section == null ? '' : tr(section.title),
          onTap: () => Navigator.of(context).push(
            FastPageRoute<void>(
              builder: (_) => _DuaReaderPage(
                title: tr('نتائج البحث', 'Search results'),
                items: results,
                sectionTitles: {
                  for (final entry in data.sections) entry.id: tr(entry.title),
                },
                initialIndex: index,
              ),
            ),
          ),
        );
      },
    );
  }
}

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

class _DuaLibraryData {
  _DuaLibraryData({required this.sections, required this.items})
    : sectionById = {for (final section in sections) section.id: section};

  final List<_DuaSection> sections;
  final List<_DuaItem> items;
  final Map<String, _DuaSection> sectionById;

  factory _DuaLibraryData.fromJson(Map<String, dynamic> json) {
    // Read the original supplied JSON directly: الفهرس + المطالب.
    final sourceIndex = json['الفهرس'];
    final sourceSections = json['المطالب'];
    if (sourceIndex is List && sourceSections is Map) {
      final sections = <_DuaSection>[];
      final allItems = <_DuaItem>[];
      var itemOrder = 1;

      for (
        var sectionIndex = 0;
        sectionIndex < sourceIndex.length;
        sectionIndex++
      ) {
        final sourceTitle = sourceIndex[sectionIndex];
        if (sourceTitle is! String) {
          throw const FormatException('Invalid section title in الفهرس.');
        }
        final sourceDuas = sourceSections[sourceTitle];
        if (sourceDuas is! List) {
          throw FormatException('Missing dua list for section: $sourceTitle');
        }

        final colon = sourceTitle.indexOf(':');
        // Keep the original ordinal label and make the chapter name easy to scan,
        // similar to the named chapter rows in the Hadith Library.
        final displayTitle = colon >= 0
            ? '${sourceTitle.substring(0, colon).trim()} | ${sourceTitle.substring(colon + 1).trim()}'
            : sourceTitle.trim();
        final sectionId = 'section_${sectionIndex + 1}';
        final section = _DuaSection(
          id: sectionId,
          title: displayTitle,
          startPage: 0,
          endPage: 0,
        );
        final sectionItems = <_DuaItem>[];

        for (var duaIndex = 0; duaIndex < sourceDuas.length; duaIndex++) {
          final duaText = sourceDuas[duaIndex];
          if (duaText is! String) {
            throw FormatException('Invalid dua text in section: $sourceTitle');
          }
          if (duaText.trim().isEmpty) continue;
          final item = _DuaItem(
            id: 'dua_${sectionIndex + 1}_${duaIndex + 1}',
            page: itemOrder++,
            sectionId: sectionId,
            text: duaText,
          );
          sectionItems.add(item);
          allItems.add(item);
        }
        section.items = sectionItems;
        sections.add(section);
      }
      if (sections.isEmpty || allItems.isEmpty) {
        throw const FormatException(
          'The supplied dua JSON contains no content.',
        );
      }
      return _DuaLibraryData(sections: sections, items: allItems);
    }

    // Backward compatibility with the earlier generated schema.
    final sections = (json['sections'] as List<dynamic>)
        .map((entry) => _DuaSection.fromJson(entry as Map<String, dynamic>))
        .toList(growable: false);
    final sectionById = {for (final section in sections) section.id: section};
    final items = (json['items'] as List<dynamic>)
        .map((entry) => _DuaItem.fromJson(entry as Map<String, dynamic>))
        .where((item) => item.text.trim().isNotEmpty)
        .toList(growable: false);
    for (final section in sections) {
      section.items = items
          .where((item) => item.sectionId == section.id)
          .toList(growable: false);
    }
    if (sectionById.length != sections.length) {
      throw const FormatException('Duplicate dua section identifiers.');
    }
    return _DuaLibraryData(sections: sections, items: items);
  }
}

class _DuaSection {
  _DuaSection({
    required this.id,
    required this.title,
    required this.startPage,
    required this.endPage,
  });

  final String id;
  final String title;
  final int startPage;
  final int endPage;
  List<_DuaItem> items = const [];

  factory _DuaSection.fromJson(Map<String, dynamic> json) => _DuaSection(
    id: json['id'] as String,
    title: json['title'] as String,
    startPage: json['startPage'] as int,
    endPage: json['endPage'] as int,
  );
}

class _DuaItem {
  _DuaItem({
    required this.id,
    required this.page,
    required this.sectionId,
    required this.text,
  }) : normalizedText = _normalizeArabic(text);

  final String id;
  final int page;
  final String sectionId;
  final String text;
  final String normalizedText;

  factory _DuaItem.fromJson(Map<String, dynamic> json) => _DuaItem(
    id: json['id'] as String,
    page: json['page'] as int,
    sectionId: json['sectionId'] as String,
    text: json['text'] as String,
  );
}

List<_DuaItem> _searchDuas(
  List<_DuaItem> items,
  String query,
  bool requireAllWords,
) {
  final queryWords = query.split(' ').where((word) => word.length >= 2).toSet();
  if (queryWords.isEmpty) return const [];

  final ranked = <({_DuaItem item, int matches, double score})>[];
  for (final item in items) {
    final candidateWords = item.normalizedText
        .split(' ')
        .where((word) => word.length >= 2)
        .toSet();
    var matches = 0;
    var score = 0.0;

    for (final queryWord in queryWords) {
      final wordScore = _matchWord(queryWord, candidateWords);
      if (wordScore > 0) {
        matches++;
        score += wordScore;
      }
    }

    final isMatch = requireAllWords
        ? matches == queryWords.length
        : matches > 0;
    if (isMatch) {
      ranked.add((item: item, matches: matches, score: score));
    }
  }

  ranked.sort((a, b) {
    final byMatches = b.matches.compareTo(a.matches);
    if (byMatches != 0) return byMatches;
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.item.page.compareTo(b.item.page);
  });
  return ranked.take(100).map((entry) => entry.item).toList(growable: false);
}

double _matchWord(String query, Set<String> words) {
  if (words.contains(query)) return 3;

  for (final word in words) {
    if (word.contains(query) || query.contains(word)) {
      if (query.length >= 3 && word.length >= 3) return 1.8;
    }
  }

  final maxDistance = query.length <= 4 ? 1 : 2;
  var bestDistance = maxDistance + 1;
  for (final word in words) {
    if ((word.length - query.length).abs() > maxDistance) continue;
    final distance = _levenshtein(query, word, maxDistance);
    if (distance < bestDistance) bestDistance = distance;
    if (bestDistance == 1) break;
  }
  if (bestDistance == 1) return 1.2;
  if (bestDistance == 2) return .8;
  return 0;
}

int _levenshtein(String a, String b, int limit) {
  if (a == b) return 0;
  if ((a.length - b.length).abs() > limit) return limit + 1;
  var previous = List<int>.generate(b.length + 1, (index) => index);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0);
    current[0] = i;
    var rowMinimum = current[0];
    for (var j = 1; j <= b.length; j++) {
      final substitution = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final value = [
        current[j - 1] + 1,
        previous[j] + 1,
        previous[j - 1] + substitution,
      ].reduce((x, y) => x < y ? x : y);
      current[j] = value;
      if (value < rowMinimum) rowMinimum = value;
    }
    if (rowMinimum > limit) return limit + 1;
    previous = current;
  }
  return previous[b.length];
}

String _normalizeArabic(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[^\u0621-\u064A0-9a-zA-Z]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _DuaSectionTile extends StatelessWidget {
  const _DuaSectionTile({
    required this.index,
    required this.section,
    required this.itemCount,
    required this.onTap,
  });

  final int index;
  final _DuaSection section;
  final int itemCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: .38),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: appPalette.icon.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  '$index',
                  style: TextStyle(
                    color: appPalette.icon,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(section.title),
                      style: TextStyle(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isEnglish ? '$itemCount duas' : '$itemCount دعاءً',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isEnglish
                    ? Icons.chevron_right_rounded
                    : Icons.chevron_left_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoDuaResults extends StatelessWidget {
  const _NoDuaResults();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 42,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            tr('لم نعثر على نتائج'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'جرّب كلمة أقصر أو غيّر الفلترة. البحث يتجاهل التشكيل والهمزات ويقارب الكلمات المتشابهة.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.8,
            ),
          ),
        ],
      ),
    ),
  );
}

class _DuaLoadError extends StatelessWidget {
  const _DuaLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Colors.redAccent,
            size: 40,
          ),
          const SizedBox(height: 10),
          Text(
            tr('تعذّر تحميل الأدعية', 'Could not load duas'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            tr('تحقّق من وجود assets/duas/duas.json ثم حاول مرة أخرى.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: Text(tr('إعادة المحاولة'))),
        ],
      ),
    ),
  );
}
