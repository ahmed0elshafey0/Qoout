import 'package:flutter/material.dart';
import '../app_localizations.dart';
import '../data/asma_ul_husna.dart';

class AsmaUlHusnaPage extends StatefulWidget {
  const AsmaUlHusnaPage({super.key});

  @override
  State<AsmaUlHusnaPage> createState() => _AsmaUlHusnaPageState();
}

class _AsmaUlHusnaPageState extends State<AsmaUlHusnaPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filtered = asmaUlHusna.where((item) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      return item.name.contains(q) ||
          item.meaningAr.contains(q) ||
          item.meaningEn.toLowerCase().contains(q) ||
          item.transliteration.toLowerCase().contains(q);
    }).toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('أسماء الله الحسنى', 'The 99 Names of Allah')),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: tr('ابحث عن اسم أو معنى...', 'Search a name or meaning…'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr('مسح البحث', 'Clear search'),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest.withValues(alpha: .45),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
              child: Text(
                tr(
                  'وَلِلَّهِ الْأَسْمَاءُ الْحُسْنَىٰ فَادْعُوهُ بِهَا',
                  'And to Allah belong the best names, so invoke Him by them.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  height: 1.7,
                  fontSize: 14,
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(child: Text(tr('لا توجد نتائج مطابقة', 'No matching names found')))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 9),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(color: colors.outlineVariant.withValues(alpha: .5)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: .09),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('${item.number}', style: TextStyle(color: colors.primary, fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.name,
                                      textDirection: TextDirection.rtl,
                                      style: TextStyle(fontSize: 20, color: colors.onSurface, fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      isEnglish ? item.meaningEn : item.meaningAr,
                                      textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
                                      style: TextStyle(color: colors.onSurfaceVariant, height: 1.45, fontSize: 13),
                                    ),
                                    if (isEnglish) ...[
                                      const SizedBox(height: 2),
                                      Text(item.transliteration, style: TextStyle(color: colors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: Text(
                tr(
                  'هذه قائمة مشهورة متداولة، وقد تختلف بعض القوائم في ترتيب الأسماء أو في إدراج بعض الأسماء ضمن التعداد. ومعانيها هنا موجزة للتعريف.',
                  'This is a commonly used enumeration. Lists may differ in ordering or inclusion; meanings here are brief explanations.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10.5, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
