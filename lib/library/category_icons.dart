import 'package:flutter/material.dart';

import '../qoout_svg_icons.dart';

const shamelaLibraryPath = 'books/shamela_liberary';

// Material fallbacks for Shamela's stable category IDs.
const shamelaCategoryIcons = <int, IconData>{
  1: Icons.mosque_outlined, // العقيدة
  2: Icons.forum_outlined, // الفرق والردود
  4: Icons.lightbulb_outline_rounded, // علوم القرآن
  5: Icons.record_voice_over_outlined, // التجويد والقراءات
  6: Icons.auto_stories_outlined, // كتب السنة
  7: Icons.comment_outlined, // شروح الحديث
  8: Icons.account_tree_outlined, // التخريج والأطراف
  9: Icons.fact_check_outlined, // العلل والسؤالات
  10: Icons.school_outlined, // علوم الحديث
  11: Icons.hub_outlined, // أصول الفقه
  12: Icons.rule_rounded, // القواعد الفقهية
  13: Icons.psychology_outlined, // المنطق
  14: Icons.balance_rounded, // الفقه الحنفي
  15: Icons.balance_rounded, // الفقه المالكي
  16: Icons.balance_rounded, // الفقه الشافعي
  17: Icons.balance_rounded, // الفقه الحنبلي
  18: Icons.balance_rounded, // الفقه العام
  19: Icons.quiz_outlined, // مسائل فقهية
  20: Icons.gavel_rounded, // السياسة الشرعية والقضاء
  21: Icons.account_balance_wallet_outlined, // الفرائض والوصايا
  22: Icons.question_answer_outlined, // الفتاوى
  23: Icons.favorite_border_rounded, // الرقائق والآداب والأذكار
  24: Icons.history_edu_rounded, // السيرة النبوية
  25: Icons.history_rounded, // التاريخ
  26: Icons.badge_outlined, // التراجم والطبقات
  27: Icons.schema_outlined, // الأنساب
  28: Icons.travel_explore_rounded, // البلدان والرحلات
  29: Icons.translate_rounded, // اللغة
  30: Icons.find_in_page_outlined, // الغريب والمعاجم
  31: Icons.spellcheck_rounded, // النحو والصرف
  32: Icons.edit_note_rounded, // الأدب
  33: Icons.graphic_eq_rounded, // العروض والقوافي
  34: Icons.draw_outlined, // الشعر والدواوين
  35: Icons.auto_awesome_outlined, // البلاغة
  36: Icons.collections_bookmark_outlined, // الجوامع
  37: Icons.format_list_bulleted_rounded, // الفهارس والأدلة
  38: Icons.medical_services_outlined, // الطب
  39: Icons.library_books_outlined, // كتب عامة
  40: Icons.science_outlined, // علوم أخرى
};
const _shamelaIslamicons = <int, String>{
  1: 'aqidah-heart',
  3: 'tafsir',
  4: 'asbab-al-nuzul',
  5: 'tajweed',
  6: 'hadith-books',
  7: 'sharh',
  8: 'isnad',
  10: 'hadith-book',
  14: 'fiqh-book',
  15: 'fiqh-book',
  16: 'fiqh-book',
  17: 'fiqh-book',
  18: 'fiqh',
  21: 'inheritance',
  22: 'fatwas',
  23: 'tazkiyah',
  24: 'seerah',
  25: 'islamic-history',
  26: 'biographies',
  27: 'genealogy',
  30: 'dictionary',
  31: 'grammar',
  34: 'poetry',
  39: 'books',
};

int? _shamelaCategoryId(String category) {
  final prefixEnd = category.indexOf('__');
  return prefixEnd < 1 ? null : int.tryParse(category.substring(0, prefixEnd));
}

String? shamelaCategoryIslamIcon(String path) =>
    _shamelaIslamicons[_shamelaCategoryId(path.split('/').last)];

// A book path keeps its category segment both in the catalog and on disk.
Widget? shamelaBookCategoryGlyph(
  String? bookPath, {
  required Color color,
  required double size,
}) {
  if (bookPath == null || !bookPath.startsWith('$shamelaLibraryPath/')) {
    return null;
  }
  final relativePath = bookPath.substring(shamelaLibraryPath.length + 1);
  final separator = relativePath.indexOf('/');
  if (separator < 1) return null;
  final category = relativePath.substring(0, separator);
  final id = _shamelaCategoryId(category);
  if (id != 3 && !shamelaCategoryIcons.containsKey(id)) {
    return null;
  }
  return shamelaCategoryGlyph(category, color: color, size: size);
}

Widget shamelaCategoryGlyph(
  String path, {
  required Color color,
  required double size,
}) {
  final id = _shamelaCategoryId(path.split('/').last);
  if (id == 3) return QooutAyahIcon(color: color, size: size);
  final islamIcon = _shamelaIslamicons[id];
  return islamIcon == null
      ? Icon(
          shamelaCategoryIcons[id] ?? Icons.category_outlined,
          color: color,
          size: size,
        )
      : QooutIslamIcon(islamIcon, color: color, size: size);
}
