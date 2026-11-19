// Run from the project root: dart run tool/check_quran_audio.dart
// ignore_for_file: avoid_relative_lib_imports
// Pure Dart: the timing/recitation rules can be verified without an Android SDK.
import 'dart:convert';
import 'dart:io';

import '../lib/quran/audio/audio_models.dart';
import '../lib/tafsir/tafsir_catalog.dart' show quranVerseCounts;

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void main() {
  var verses = 0, chapters = 0;
  for (final reader in [118, 112, 53, 30, 54, 31, 1]) {
    final raw = jsonDecode(
      File('assets/quran_audio/timings_$reader.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    check(raw['read'] == reader, 'Recording mismatch');
    final timings = QuranAudioTimings.fromJson(raw);
    check(timings.surahs.length == 114, 'Incomplete Quran for reader $reader');
    for (var surah = 1; surah <= 114; surah++) {
      final rows = timings.chapter(surah);
      check(rows.length == quranVerseCounts[surah - 1], 'Missing ayahs');
      for (var a = 1; a <= rows.length; a++) {
        final timing = timings.verse(AudioVerse(surah, a));
        check(
          timings.ayahAt(surah, timing.startMs) == a,
          'Wrong start boundary $reader:$surah:$a',
        );
        check(
          timings.ayahAt(surah, timing.endMs - 1) == a,
          'Wrong end boundary $reader:$surah:$a',
        );
        verses++;
      }
      chapters++;
    }
  }
  check(AudioVerse(1, 7).next == AudioVerse(2, 1), 'Surah transition');
  check(AudioVerse(2, 1).previous == AudioVerse(1, 7), 'Reverse transition');
  check(AudioVerse(114, 6).next == null, 'End of Quran');
  check(AudioVerse(1, 1).previous == null, 'Beginning of Quran');
  final range = AudioRange(AudioVerse(1, 6), AudioVerse(2, 2));
  check(
    range.contains(AudioVerse(1, 6)) && range.contains(AudioVerse(2, 2)),
    'Inclusive range',
  );
  check(!range.contains(AudioVerse(2, 3)), 'Exclusive out-of-range ayah');
  AudioStep? step(
    AudioVerse current, {
    bool ayah = false,
    bool loop = false,
    int pass = 1,
    int repeatCount = 3,
  }) =>
      nextAudioStep(
        range: range,
        current: current,
        repeatAyah: ayah,
        repeatRange: loop,
        pass: pass,
        repeatCount: repeatCount,
      );
  check(
    step(AudioVerse(1, 7))?.verse == AudioVerse(2, 1),
    'Continue across surahs',
  );
  check(step(AudioVerse(2, 2)) == null, 'Stop after chosen end');
  check(
    step(AudioVerse(2, 2), loop: true)?.verse == range.start,
    'Repeat range',
  );
  check(step(AudioVerse(1, 6), ayah: true)?.pass == 2, 'Repeat ayah twice');
  check(
    step(AudioVerse(1, 6), ayah: true, pass: 3)?.verse == AudioVerse(1, 7),
    'Advance after 3 plays',
  );
  check(
    step(AudioVerse(2, 2), ayah: true, pass: 3) == null,
    'Stop after final repeated ayah',
  );
  check(
    step(AudioVerse(2, 2), ayah: true, loop: true, pass: 3)?.verse ==
        range.start,
    'Combined repeats',
  );
  // Every user-selectable count repeats exactly N times, then advances.
  for (var count = 2; count <= 10; count++) {
    for (var play = 1; play < count; play++) {
      final again = step(AudioVerse(1, 6),
          ayah: true, pass: play, repeatCount: count);
      check(again?.verse == AudioVerse(1, 6) &&
          again?.pass == play + 1,
          'Repeat count $count stopped early at play $play');
    }
    check(step(AudioVerse(1, 6),
            ayah: true, pass: count, repeatCount: count)?.verse ==
        AudioVerse(1, 7), 'Repeat count $count did not advance');
  }
  for (final make in [
    () => AudioVerse(0, 1),
    () => AudioVerse(114, 7),
    () => AudioRange(AudioVerse(2, 1), AudioVerse(1, 7)),
  ]) {
    var threw = false;
    try {
      make();
    } catch (_) {
      threw = true;
    }
    check(threw, 'Invalid boundary accepted');
  }
  final malformed = {
    'surahs': {
      '112': [
        [0, 0],
        [0, 1],
        [1, 2],
        [2, 3],
      ],
    },
  };
  var rejected = false;
  try {
    QuranAudioTimings.fromJson(malformed);
  } on FormatException {
    rejected = true;
  }
  check(rejected, 'Zero-duration ayah accepted');
  stdout.writeln(
    'PASS: $chapters chapters, $verses verse boundaries; range, repeat, transitions and invalid data checks.',
  );
}
