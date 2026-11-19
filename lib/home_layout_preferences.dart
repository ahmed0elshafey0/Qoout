import 'package:shared_preferences/shared_preferences.dart';

/// Optional dashboard sections. The daily summary and Quran/Dhikr shortcuts
/// stay pinned above these sections regardless of the saved preferences.
class HomeLayoutPreferences {
  HomeLayoutPreferences._();

  static const String orderKey = 'qoout_home_section_order_v1';
  static const String hiddenKey = 'qoout_home_hidden_sections_v1';
  static const List<String> defaultOrder = <String>[
    'hadith', 'library', 'dua', 'asma', 'tools',
  ];

  static List<String> normalizeOrder(List<String>? stored) {
    final result = <String>[];
    for (final id in <String>[...?stored, ...defaultOrder]) {
      if (defaultOrder.contains(id) && !result.contains(id)) result.add(id);
    }
    // Existing v1 layouts predate the Names of Allah card. Insert the new
    // section just under Dua rather than leaving it after Tools.
    if (stored != null && !stored.contains('asma')) {
      result.remove('asma');
      final afterDua = result.indexOf('dua');
      result.insert(afterDua < 0 ? result.length : afterDua + 1, 'asma');
    }
    return result;
  }

  static Set<String> normalizeHidden(List<String>? stored) =>
      (stored ?? const <String>[])
          .where(defaultOrder.contains)
          .toSet();

  static Future<({List<String> order, Set<String> hidden})> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      order: normalizeOrder(prefs.getStringList(orderKey)),
      hidden: normalizeHidden(prefs.getStringList(hiddenKey)),
    );
  }

  static Future<void> save(List<String> order, Set<String> hidden) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(orderKey, normalizeOrder(order));
    await prefs.setStringList(hiddenKey,
        defaultOrder.where(hidden.contains).toList(growable: false));
  }
}
