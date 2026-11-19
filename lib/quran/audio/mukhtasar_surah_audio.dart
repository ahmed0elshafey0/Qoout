/// The actual audio edition of Al-Mukhtasar fi Tafsir al-Quran:
/// Quran verses: Shaykh Sabir Abd Al-Hakam;
/// brief interpretation: Dr Abdullah Al-Asmari.
///
/// These publishers offer *one recording per entire surah*, not verse files.
/// Never attach ayah timestamps or a moving Mushaf highlight to this audio.
/// Source: https://islamhouse.com/ar/audios/2831529/
/// Mirror index: https://alfiqh.net/المختصر-في-تفسير-القرآن-الكريم/
class MukhtasarSurahAudio {
  const MukhtasarSurahAudio._();

  static List<Uri> sources(int surah) {
    if (surah < 1 || surah > 114) {
      throw RangeError.range(surah, 1, 114, 'surah');
    }
    final number = surah.toString().padLeft(3, '0');
    return [
      Uri.https('d1.islamhouse.com',
          '/data/ar/ih_sounds/chain_01/mokhtasar-fe-tafceer/ar-$number-mokhtasar-fe-tafceer.mp3'),
      Uri.https('archive.org', '/download/Mukhtasar_fi_Tafsir/$number.mp3'),
    ];
  }
}
