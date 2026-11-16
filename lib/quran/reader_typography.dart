import 'package:flutter/material.dart';

/// The original Unicode KFGQPC font, independent of the app UI font.
const quranMetadataStyle = TextStyle(
  fontFamily: 'KFGQPC Uthman Taha Naskh',
  fontFamilyFallback: ['Roboto'],
);

String quranIndicDigits(Object value) => value.toString().replaceAllMapped(
  RegExp('[0-9]'), (match) => '٠١٢٣٤٥٦٧٨٩'[int.parse(match.group(0)!)]);

String quranJuzName(int juz) {
  const names = [
    'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس',
    'السادس', 'السابع', 'الثامن', 'التاسع', 'العاشر',
    'الحادي عشر', 'الثاني عشر', 'الثالث عشر', 'الرابع عشر', 'الخامس عشر',
    'السادس عشر', 'السابع عشر', 'الثامن عشر', 'التاسع عشر', 'العشرون',
    'الحادي والعشرون', 'الثاني والعشرون', 'الثالث والعشرون', 'الرابع والعشرون', 'الخامس والعشرون',
    'السادس والعشرون', 'السابع والعشرون', 'الثامن والعشرون', 'التاسع والعشرون', 'الثلاثون',
  ];
  if (juz < 1 || juz > names.length) throw RangeError.range(juz, 1, names.length, 'juz');
  return 'الجزء ${names[juz - 1]}';
}
