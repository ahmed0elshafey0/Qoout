part of '../hadith_library.dart';

class HadithChaptersPage extends StatefulWidget {
  final HadithBook book;
  const HadithChaptersPage({super.key, required this.book});

  @override
  State<HadithChaptersPage> createState() => _HadithChaptersPageState();
}

class _HadithChaptersPageState extends State<HadithChaptersPage> {
  List<String> _chapters = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final paths = await BookStorageService.instance.chapterFiles(
        group: widget.book.group,
        bookId: widget.book.id,
      );
      if (mounted) setState(() => _chapters = paths);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _arabicOrdinal(int value) {
    const words = <int, String>{
      1: 'الأول', 2: 'الثاني', 3: 'الثالث', 4: 'الرابع', 5: 'الخامس',
      6: 'السادس', 7: 'السابع', 8: 'الثامن', 9: 'التاسع', 10: 'العاشر',
      11: 'الحادي عشر', 12: 'الثاني عشر', 13: 'الثالث عشر',
      14: 'الرابع عشر', 15: 'الخامس عشر', 16: 'السادس عشر',
      17: 'السابع عشر', 18: 'الثامن عشر', 19: 'التاسع عشر', 20: 'العشرون',
    };
    return words[value] ?? value.toString();
  }

  String _chapterLabel(String path) {
    final name = path.split(Platform.pathSeparator).last.replaceAll('.json', '');
    if (name == 'all') return tr('جميع الأحاديث');
    if (name == 'introduction') return tr('المقدمة');
    final chapterNumber = int.tryParse(name);
    if (chapterNumber == null) return name;
    final chapterTitle = widget.book.chapters[chapterNumber];
    final actualTitle = isEnglish
        ? (chapterTitle?.english ?? '')
        : (chapterTitle?.arabic ?? '');
    final ordinal = isEnglish ? '$chapterNumber' : _arabicOrdinal(chapterNumber);
    final prefix = isEnglish ? 'Chapter $ordinal' : 'الباب $ordinal';
    return actualTitle.isEmpty ? prefix : '$prefix | $actualTitle';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.displayTitle, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: tr('بحث في الكتاب'),
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.push(
              context,
              FastPageRoute(builder: (_) => HadithSearchPage(book: widget.book)),
            ),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _green))
          : _error != null
              ? Center(child: Text(isEnglish ? 'Could not read the downloaded book: $_error' : 'تعذرت قراءة الكتاب المحمّل: $_error'))
              : _chapters.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          tr('لا توجد ملفات أبواب لهذا الكتاب. احذف الكتاب ثم أعد تحميله.'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      // Item 0 is the author line (+ spacing); every following
                      // item is one chapter, built lazily as it scrolls into view.
                      itemCount: _chapters.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(widget.book.displayAuthor, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                          );
                        }
                        final path = _chapters[index - 1];
                        final label = _chapterLabel(path);
                        return Card(
                          color: theme.colorScheme.surface,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: theme.dividerColor),
                          ),
                          child: ListTile(
                            leading: Icon(Icons.library_books_outlined, color: appPalette.icon),
                            title: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface)),
                            trailing: Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
                            onTap: () => Navigator.push(
                              context,
                              FastPageRoute(builder: (_) => HadithReaderPage(book: widget.book, path: path, title: label)),
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}

class _Hadith {
  final int? id;
  final int? idInBook;
  final int? chapterId;
  final int? bookId;
  final String arabic;
  final String narrator;
  final String english;
  final String grade;

  _Hadith.fromJson(Map<String, dynamic> json)
      : id = intValue(json['id']),
        idInBook = intValue(json['idInBook']),
        chapterId = intValue(json['chapterId']),
        bookId = intValue(json['bookId']),
        arabic = (json['arabic'] ?? '').toString(),
        narrator = (json['english'] is Map ? (json['english']['narrator'] ?? '') : '').toString(),
        english = (json['english'] is Map ? (json['english']['text'] ?? '') : '').toString(),
        grade = _gradeText(json['grade'] ?? json['gradeArabic'] ?? json['hukm'] ?? json['status'] ?? json['grades']);

  static int? intValue(dynamic value) => value is int ? value : int.tryParse('$value');

  static String _gradeText(dynamic value) {
    if (value == null) return '';
    if (value is String || value is num) return value.toString().trim();
    if (value is List) {
      for (final item in value) {
        final result = _gradeText(item);
        if (result.isNotEmpty) return result;
      }
    }
    if (value is Map) {
      for (final key in const ['arabic', 'grade', 'hukm', 'status', 'text', 'name']) {
        final result = _gradeText(value[key]);
        if (result.isNotEmpty) return result;
      }
    }
    return '';
  }
}

Future<List<_Hadith>> _readHadiths(String path) =>
    compute(_readHadithFile, path, debugLabel: 'hadith.decode');

Future<List<_Hadith>> _readHadithFile(String path) async {
  final raw = await File(path).readAsString();
  final decoded = jsonDecode(raw);
  final list = decoded is List
      ? decoded
      : (decoded is Map && decoded['hadiths'] is List ? decoded['hadiths'] as List : const []);
  return list
      .whereType<Map>()
      .map((entry) => _Hadith.fromJson(Map<String, dynamic>.from(entry)))
      .where((hadith) => hadith.arabic.trim().isNotEmpty)
      .toList();
}
