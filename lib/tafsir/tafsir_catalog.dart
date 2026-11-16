class TafsirEdition {
  const TafsirEdition({required this.id, required this.slug, required this.title,
    required this.author, required this.description, required this.source, required this.bytes});
  final String id, slug, title, author, description, source;
  final int bytes;
  static const release = 'v1.2.1';
  String get version => release;
}

// QUL resources, distributed via the pinned spa5k/tafsir_api release.
const tafsirCatalog = <TafsirEdition>[
  TafsirEdition(id: 'mukhtasar', slug: 'ar-tafsir-al-mukhtasar', title: 'المختصر في تفسير القرآن الكريم', author: 'مركز تفسير للدراسات القرآنية', description: 'شرح موجز لمعاني الآيات.', source: 'https://qul.tarteel.ai/resources/tafsir/251', bytes: 2258310),
  TafsirEdition(id: 'muyassar', slug: 'ar-tafsir-muyassar', title: 'التفسير الميسر', author: 'مجمع الملك فهد لطباعة المصحف الشريف', description: 'تفسير ميسر لمعاني القرآن.', source: 'https://qul.tarteel.ai/resources/tafsir/38', bytes: 3151034),
  TafsirEdition(id: 'saadi', slug: 'ar-tafsir-as-saadi', title: 'تفسير السعدي', author: 'عبد الرحمن بن ناصر السعدي', description: 'تيسير الكريم الرحمن في تفسير كلام المنان.', source: 'https://qul.tarteel.ai/resources/tafsir/308', bytes: 39045656),
  TafsirEdition(id: 'ibn_kathir', slug: 'ar-tafsir-ibn-kathir', title: 'تفسير ابن كثير', author: 'إسماعيل بن عمر بن كثير', description: 'تفسير القرآن العظيم.', source: 'https://qul.tarteel.ai/resources/tafsir/22', bytes: 89802658),
];

const quranVerseCounts = <int>[
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99,
  128, 111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60,
  34, 30, 73, 54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37,
  35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13,
  14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40,
  31, 50, 40, 46, 42, 29, 19, 36, 25, 22, 17, 19, 26, 30, 20,
  15, 21, 11, 8, 8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5,
  4, 7, 3, 6, 3, 5, 4, 5, 6,
];

int tafsirVerseId(int surah, int ayah) {
  if (surah < 1 || surah > 114 || ayah < 1 || ayah > quranVerseCounts[surah - 1]) {
    throw RangeError('Invalid Quran verse');
  }
  return quranVerseCounts.take(surah - 1).fold(0, (a, b) => a + b) + ayah;
}

(int, int) tafsirVersePosition(int id) {
  if (id < 1 || id > 6236) throw RangeError.range(id, 1, 6236);
  for (var surah = 1; surah <= 114; surah++) {
    if (id <= quranVerseCounts[surah - 1]) return (surah, id);
    id -= quranVerseCounts[surah - 1];
  }
  throw StateError('Invalid verse');
}
