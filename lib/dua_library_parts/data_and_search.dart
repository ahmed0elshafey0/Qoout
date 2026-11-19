part of '../dua_library.dart';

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
