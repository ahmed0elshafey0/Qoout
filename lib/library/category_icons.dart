import 'package:flutter/material.dart';

// Shamela's stable category IDs. Icons come from Flutter Material Icons.
const shamelaCategoryIcons = <int, IconData>{
  1: Icons.mosque_outlined, // العقيدة
  2: Icons.forum_outlined, // الفرق والردود
  3: Icons.menu_book_rounded, // التفسير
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
IconData shamelaCategoryIcon(String path) {
  final name = path.split('/').last;
  final id = int.tryParse(name.split('__').first);
  return shamelaCategoryIcons[id] ?? Icons.category_outlined;
}
