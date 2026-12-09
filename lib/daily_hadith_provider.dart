import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';

import 'data/daily_hadiths.dart';

const _variantOnlyPhrases = <String>[
  'بمثل هذا الحديث',
  'بمثل حديث',
  'بهذا الاسناد',
  'بمثل هذا الاسناد',
  'مثل هذا الحديث',
  'بمثله',
  'نحوه',
  'نحوها',
  'لم يذكر',
  'ولم يذكر',
];

String _normalizeArabic(String value) {
  return value
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp('[إأآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Public for focused tests and for preventing incomplete chain-only entries
/// from becoming the daily hadith.
bool isUsableDailyHadithText(String arabic) {
  final text = arabic.trim();
  if (text.length < 35) return false;

  final normalized = _normalizeArabic(text);
  if (!normalized.contains('رسول الله') &&
      !normalized.contains('النبي') &&
      !normalized.contains('نبي الله')) {
    return false;
  }

  // A few source datasets include alternate-chain records whose entire body
  // says only "with the like of this hadith". Those are not a standalone
  // hadith for a daily card and caused the issue seen in Muslim no. 13.
  for (final phrase in _variantOnlyPhrases) {
    final at = normalized.lastIndexOf(phrase);
    if (at < 0) continue;
    final after = normalized.substring(at + phrase.length).trim();
    final hasIndependentMatnAfter = RegExp(
      r'(قال|يقول|كان|كانت|رايت|سمعت|فقال|فعل|نهى|امر|«|"|\u201c)',
    ).hasMatch(after);
    if (hasIndependentMatnAfter) continue;

    // A complete matn may itself be followed by a variant note. Only reject
    // when the Prophet's attribution is immediately followed by the variant
    // phrase, as in the chain-only record from the user's screenshot.
    final attributionPositions = <int>[
      normalized.lastIndexOf('رسول الله'),
      normalized.lastIndexOf('النبي'),
      normalized.lastIndexOf('نبي الله'),
    ].where((index) => index >= 0).toList();
    final attributionAt = attributionPositions.isEmpty
        ? -1
        : attributionPositions.reduce((a, b) => a > b ? a : b);
    final beforeVariant = attributionAt < 0
        ? ''
        : normalized.substring(attributionAt, at);
    if (beforeVariant.length < 40) return false;
  }

  // Reject records that name the Prophet ﷺ but provide no reported action,
  // saying, question, command, or description after the attribution.
  final hasReport = RegExp(
    r'(قال|يقول|كان|كانت|رايت|سمعت|فقال|سال|نهى|امر|بعث|دخل|خرج|مر على|راي)',
  ).hasMatch(normalized);
  return hasReport;
}

/// Converts the user's supplied Arabic JSON database to daily hadith cards.
/// The JSON is preserved as provided; only rows without an actual matn,
/// without a numeric id, or without a supplied grade are skipped.
List<DailyHadith> parseProvidedDailyHadiths(dynamic decoded) {
  if (decoded is! List) return const <DailyHadith>[];

  final result = <DailyHadith>[];
  final seenNumbers = <int>{};

  for (final item in decoded) {
    if (item is! Map) continue;
    final row = Map<String, dynamic>.from(item);
    final idValue = row['رقم الحديث'];
    final number = idValue is int ? idValue : int.tryParse('$idValue');
    final text = (row['نص الحديث'] ?? '').toString().trim();
    final rawGrade = (row['حكم الحديث'] ?? '').toString().trim();

    // Record 57 in the supplied file has an empty matn; do not invent one.
    if (number == null || number <= 0 || text.isEmpty || rawGrade.isEmpty) {
      continue;
    }
    if (!seenNumbers.add(number)) continue;

    final gradeMatch = RegExp(r'^(.+?)\s*\((.+)\)\s*$').firstMatch(rawGrade);
    final grade = gradeMatch?.group(1)?.trim() ?? rawGrade;
    final gradeDetails = gradeMatch?.group(2)?.trim() ?? '';

    result.add(DailyHadith(
      text: text,
      narrator: (row['الراوي'] ?? '').toString().trim(),
      source: 'حديث رقم ($number)',
      grade: grade,
      gradeDetails: gradeDetails,
      lesson: (row['شرح الحديث'] ?? '').toString().trim(),
      scholar: (row['الشارح'] ?? '').toString().trim(),
      attribution: (row['العنعنة والمتن'] ?? '').toString().trim(),
    ));
  }

  result.sort((a, b) {
    final aNumber = int.tryParse(RegExp(r'\((\d+)\)$').firstMatch(a.source)?.group(1) ?? '') ?? 0;
    final bNumber = int.tryParse(RegExp(r'\((\d+)\)$').firstMatch(b.source)?.group(1) ?? '') ?? 0;
    return aNumber.compareTo(bNumber);
  });
  return result;
}

/// Loads the daily-hadith pool from Qoout's dedicated curated JSON file.
/// The large book database is downloaded separately from Google Drive when a
/// user chooses to install a book; it is deliberately not bundled in the APK.
/// If the dedicated file is unavailable or invalid, use the small Dart fallback.
Future<List<DailyHadith>>? _dailyHadithPoolFuture;

Future<List<DailyHadith>> loadDailyHadiths() {
  // Cache the one bundled-pool load for the lifetime of the process. If the
  // home card is disposed/recreated after scrolling or a route transition, it
  // receives the same immutable list instead of re-reading/rebuilding it.
  return _dailyHadithPoolFuture ??= _loadDailyHadithPool();
}

List<DailyHadith> _decodeHadithPool(String raw) =>
    parseProvidedDailyHadiths(jsonDecode(raw));

Future<List<DailyHadith>> _loadDailyHadithPool() async {
  try {
    final raw = await rootBundle.loadString('assets/data/ahadith.json');
    final supplied = await compute(_decodeHadithPool, raw);
    if (supplied.isNotEmpty) {
      return List<DailyHadith>.unmodifiable(supplied);
    }
  } catch (_) {
    // Keep the daily-hadith card usable if the curated asset cannot be read.
  }

  return List<DailyHadith>.unmodifiable(
    dailyHadiths.where((item) => isUsableDailyHadithText(item.text)),
  );
}
