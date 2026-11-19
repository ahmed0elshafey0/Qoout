import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/audio/mukhtasar_cache.dart';

void main() {
  test('accepts a complete per-verse playlist without timing data', () {
    final rows = List.generate(7, (i) {
      final verse = i + 1;
      return {
        'sura_id': 1,
        'url': 'https://example.org/001${verse.toString().padLeft(3, '0')}.mp3',
      };
    });
    final result = MukhtasarCache.parseVerseLinks({
      'tafasir': {'soar': rows},
    }, 1);
    expect(result.length, 7);
    expect(result[3]!.pathSegments.last, '001003.mp3');
  });

  test('rejects a single MP3 for the complete surah', () {
    expect(
      () => MukhtasarCache.parseVerseLinks({
        'tafasir': {
          'sora': {'1': [
            {'id': 1, 'sura_id': 1, 'url': 'https://example.org/001.mp3'},
          ]},
        },
      }, 1),
      throwsFormatException,
    );
  });

  test('rejects an incomplete surah instead of guessing missing ayahs', () {
    expect(
      () => MukhtasarCache.parseVerseLinks({
        'soar': [
          {'url': 'https://example.org/001001.mp3'},
        ],
      }, 1),
      throwsFormatException,
    );
  });
}
