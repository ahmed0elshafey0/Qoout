part of '../main.dart';

/// A routine item keeps the original collection index so the guided counter
/// shares the exact same SharedPreferences keys as the existing list screen.
class _GuidedDhikrItem {
  final int storageIndex;
  final DhikrEntry entry;

  const _GuidedDhikrItem({required this.storageIndex, required this.entry});
}

void openDhikrCollection(BuildContext context, String title) {
  if (title == 'تسابيح') {
    Navigator.push(context, FastPageRoute(builder: (_) => const TasabihPage()));
    return;
  }

  if (title == 'أذكار من السنة') {
    Navigator.push(context, FastPageRoute(builder: (_) => const DhikrSunnahGroupsPage()));
    return;
  }

  const guidedTitles = {
    'أذكار الصباح',
    'أذكار المساء',
    'أذكار وأدعية بعد الصلاة',
  };
  if (guidedTitles.contains(title)) {
    final entries = adhkarFor(title);
    final items = entries.asMap().entries.map((item) => _GuidedDhikrItem(
      storageIndex: item.key,
      entry: item.value,
    )).toList(growable: false);
    Navigator.push(context, FastPageRoute(builder: (_) => GuidedTasbihPage(
      storageTitle: title,
      displayTitle: title,
      items: items,
    )));
    return;
  }

  // Personal lists remain in their existing editor/management screen.
  Navigator.push(context, FastPageRoute(builder: (_) => DhikrListPage(title: title)));
}

void _openGuidedSubset(
  BuildContext context, {
  required String storageTitle,
  required String displayTitle,
  required List<_GuidedDhikrItem> items,
}) {
  Navigator.push(context, FastPageRoute(builder: (_) => GuidedTasbihPage(
    storageTitle: storageTitle,
    displayTitle: displayTitle,
    items: items,
  )));
}

class DhikrSunnahGroupsPage extends StatelessWidget {
  const DhikrSunnahGroupsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final allItems = adhkarFor('أذكار من السنة').asMap().entries.map((item) =>
      _GuidedDhikrItem(storageIndex: item.key, entry: item.value),
    ).toList(growable: false);
    final groups = <String, List<_GuidedDhikrItem>>{};
    for (final item in allItems) {
      groups.putIfAbsent(item.entry.category, () => []).add(item);
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: Text(tr('أذكار من السنة'), style: const TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: [
          PageTitle(
            title: tr('اختر مجموعة الأذكار'),
            subtitle: tr('ابدأ بالمجموعة التي ترغب في التسبيح بها'),
          ),
          const SizedBox(height: 16),
          _SunnahGroupCard(
            title: tr('كل أذكار السنة'),
            subtitle: isEnglish
                ? '${allItems.length} remembrances in one guided session'
                : '${allItems.length} أذكار في ورد واحد متتابع',
            icon: Icons.auto_stories_rounded,
            onTap: () => _openGuidedSubset(
              context,
              storageTitle: 'أذكار من السنة',
              displayTitle: 'أذكار من السنة',
              items: allItems,
            ),
          ),
          const SizedBox(height: 12),
          ...groups.entries.map((group) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _SunnahGroupCard(
              title: tr(group.key),
              subtitle: isEnglish
                  ? '${group.value.length} remembrances'
                  : '${group.value.length} أذكار',
              icon: _sunnahGroupIcon(group.key),
              onTap: () => _openGuidedSubset(
                context,
                storageTitle: 'أذكار من السنة',
                displayTitle: 'أذكار من السنة — ${group.key}',
                items: group.value,
              ),
            ),
          )),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(context, FastPageRoute(
              builder: (_) => const DhikrListPage(title: 'أذكار من السنة'),
            )),
            icon: const Icon(Icons.view_list_rounded),
            label: Text(tr('عرض جميع الأذكار')),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              side: BorderSide(color: Theme.of(context).dividerColor),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }
}

IconData _sunnahGroupIcon(String group) {
  switch (group) {
    case 'الاستغفار والتوبة':
      return Icons.volunteer_activism_outlined;
    case 'الأدعية المأثورة':
      return Icons.front_hand_outlined;
    case 'آيات وسور من القرآن':
      return Icons.menu_book_outlined;
    case 'الحفظ والتحصين':
      return Icons.shield_outlined;
    default:
      return Icons.fingerprint_rounded;
  }
}

class _SunnahGroupCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _SunnahGroupCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .45)),
          ),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: isDark ? appPalette.tone(Color(0xFF263C30)) : const Color(0xFFE9F2EC),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: appPalette.icon),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                )),
                const SizedBox(height: 4),
                Text(subtitle, style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                )),
              ],
            )),
            Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}
