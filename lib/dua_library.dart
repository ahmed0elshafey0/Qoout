import 'app_palette.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'fast_page_route.dart';
import 'package:flutter/services.dart';

import 'app_localizations.dart';

part 'dua_library_parts/reader_page.dart';
part 'dua_library_parts/data_and_search.dart';
part 'dua_library_parts/widgets.dart';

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
          // Match the subtle hairline used by the Daily Hadith card.
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: isDark ? .16 : .24),
            width: 1.2,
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
