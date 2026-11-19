import '../../tafsir/tafsir_catalog.dart' show quranVerseCounts;

class AudioVerse implements Comparable<AudioVerse> {
  AudioVerse(this.surah, this.ayah) {
    if (surah < 1 ||
        surah > 114 ||
        ayah < 1 ||
        ayah > quranVerseCounts[surah - 1]) {
      throw RangeError('Invalid Quran verse: $surah:$ayah');
    }
  }
  final int surah, ayah;
  AudioVerse? get next => ayah < quranVerseCounts[surah - 1]
      ? AudioVerse(surah, ayah + 1)
      : surah < 114
          ? AudioVerse(surah + 1, 1)
          : null;
  AudioVerse? get previous => ayah > 1
      ? AudioVerse(surah, ayah - 1)
      : surah > 1
          ? AudioVerse(surah - 1, quranVerseCounts[surah - 2])
          : null;
  @override
  int compareTo(AudioVerse other) => surah == other.surah
      ? ayah.compareTo(other.ayah)
      : surah.compareTo(other.surah);
  @override
  bool operator ==(Object other) =>
      other is AudioVerse && other.surah == surah && other.ayah == ayah;
  @override
  int get hashCode => Object.hash(surah, ayah);
}

class AudioRange {
  AudioRange(this.start, this.end) {
    if (start.compareTo(end) > 0) {
      throw ArgumentError('Range end precedes start');
    }
  }
  factory AudioRange.surah(AudioVerse start) => AudioRange(
        start,
        AudioVerse(start.surah, quranVerseCounts[start.surah - 1]),
      );
  final AudioVerse start, end;
  bool contains(AudioVerse verse) =>
      start.compareTo(verse) <= 0 && end.compareTo(verse) >= 0;
}

class VerseTiming {
  const VerseTiming(this.startMs, this.endMs);
  final int startMs, endMs;
}

class QuranAudioTimings {
  QuranAudioTimings._(this.surahs);
  final Map<int, List<VerseTiming>> surahs;

  factory QuranAudioTimings.fromJson(Map<String, dynamic> json) {
    final result = <int, List<VerseTiming>>{};
    final chapters = json['surahs'] as Map<String, dynamic>;
    for (final entry in chapters.entries) {
      final surah = int.parse(entry.key);
      if (surah < 1 || surah > 114) {
        throw const FormatException('Invalid chapter');
      }
      final rows = entry.value as List<dynamic>;
      if (rows.length != quranVerseCounts[surah - 1]) {
        throw const FormatException('Incomplete timings');
      }
      var previous = 0;
      result[surah] = rows.map((row) {
        final pair = row as List<dynamic>;
        final start = pair[0] as int, end = pair[1] as int;
        if (start < previous || start < 0 || end <= start) {
          throw const FormatException('Invalid timing order');
        }
        previous = end;
        return VerseTiming(start, end);
      }).toList(growable: false);
    }
    return QuranAudioTimings._(result);
  }

  List<VerseTiming> chapter(int surah) =>
      surahs[surah] ??
      (throw const FormatException('Timing unavailable for this recording'));
  VerseTiming verse(AudioVerse verse) => chapter(verse.surah)[verse.ayah - 1];
  int ayahAt(int surah, int milliseconds) {
    final rows = chapter(surah);
    var lo = 0, hi = rows.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (rows[mid].startMs <= milliseconds) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo + 1;
  }
}

/// Decide after the native clip finishes. Ayah repeat is configurable
/// (2–10 plays); range repeat can still loop continuously.
class AudioStep {
  const AudioStep(this.verse, this.pass);
  final AudioVerse verse;
  final int pass;
}

AudioStep? nextAudioStep({
  required AudioRange range,
  required AudioVerse current,
  required bool repeatAyah,
  required bool repeatRange,
  required int pass,
  int repeatCount = 3,
}) {
  if (repeatCount < 2 || repeatCount > 10) {
    throw RangeError.range(repeatCount, 2, 10, 'repeatCount');
  }
  if (repeatAyah && pass < repeatCount) return AudioStep(current, pass + 1);
  final next = repeatAyah
      ? current.next
      : AudioVerse(current.surah, quranVerseCounts[current.surah - 1]).next;
  if (next != null && range.contains(next)) return AudioStep(next, 1);
  return repeatRange ? AudioStep(range.start, 1) : null;
}
