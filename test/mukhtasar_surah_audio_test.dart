import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/audio/mukhtasar_surah_audio.dart';

void main() {
  test('authentic Mukhtasar recording has two single-MP3 sources per surah', () {
    for (final surah in [1, 2, 26, 114]) {
      final sources = MukhtasarSurahAudio.sources(surah);
      expect(sources, hasLength(2));
      expect(sources.first.host, 'd1.islamhouse.com');
      expect(sources.first.path, contains('ar-${surah.toString().padLeft(3, '0')}-mokhtasar-fe-tafceer.mp3'));
      expect(sources.last.toString(),
          'https://archive.org/download/Mukhtasar_fi_Tafsir/${surah.toString().padLeft(3, '0')}.mp3');
      expect(sources.every((source) => source.scheme == 'https'), isTrue);
    }
  });

  test('invalid surah numbers do not produce audio URLs', () {
    expect(() => MukhtasarSurahAudio.sources(0), throwsRangeError);
    expect(() => MukhtasarSurahAudio.sources(115), throwsRangeError);
  });
}
