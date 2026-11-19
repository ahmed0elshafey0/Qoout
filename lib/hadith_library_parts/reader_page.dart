part of '../hadith_library.dart';

class HadithReaderPage extends StatefulWidget {
  final HadithBook book;
  final String path;
  final String title;

  const HadithReaderPage({super.key, required this.book, required this.path, required this.title});

  @override
  State<HadithReaderPage> createState() => _HadithReaderPageState();
}

const MethodChannel _hadithShareChannel = MethodChannel('com.qoout/share');

class _HadithReaderPageState extends State<HadithReaderPage> {
  late Future<List<_Hadith>> _future;
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _future = _readHadiths(widget.path);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _gradeLabel(_Hadith hadith) {
    if (hadith.grade.isNotEmpty) return hadith.grade;
    // These two collections are explicitly titled Sahih; do not infer a grade
    // for books whose data files do not provide hadith-level grading.
    if (widget.book.id == 'bukhari' || widget.book.id == 'muslim') {
      return isEnglish ? 'Sahih' : 'صحيح';
    }
    return ''; // No unverified grading is displayed.
  }

  String _shareContent(_Hadith hadith) {
    final number = hadith.idInBook ?? hadith.id ?? 0;
    final parts = <String>[
      '${widget.book.displayTitle} | ${widget.title}',
      if (_gradeLabel(hadith).isNotEmpty) 'الحكم: ${_gradeLabel(hadith)}',
      hadith.arabic,
      if (hadith.narrator.trim().isNotEmpty) hadith.narrator.trim(),
      if (hadith.english.trim().isNotEmpty) hadith.english.trim(),
    ];
    return parts.join('\n\n');
  }

  Future<void> _copyHadith(_Hadith hadith) async {
    await Clipboard.setData(ClipboardData(text: _shareContent(hadith)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('تم نسخ الحديث')), duration: const Duration(seconds: 1)),
    );
  }

  Future<void> _shareHadith(_Hadith hadith) async {
    try {
      await _hadithShareChannel.invokeMethod<void>('shareText', {
        'text': _shareContent(hadith),
        'title': tr('مشاركة الحديث'),
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEnglish ? 'Could not open sharing: ${error.message ?? ''}' : 'تعذّرت مشاركة الحديث: ${error.message ?? ''}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEnglish ? 'Sharing is not available on this device.' : 'المشاركة غير متاحة على هذا الجهاز.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(tr(widget.title), maxLines: 1, overflow: TextOverflow.ellipsis),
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
        body: FutureBuilder<List<_Hadith>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Center(child: CircularProgressIndicator(color: _green));
            }
            if (snapshot.hasError) {
              return Center(child: Text(isEnglish ? 'An error occurred while loading hadiths: ${snapshot.error}' : 'حدث خطأ أثناء تحميل الأحاديث: ${snapshot.error}'));
            }
            final items = snapshot.data ?? const <_Hadith>[];
            if (items.isEmpty) return Center(child: Text(tr('لا توجد أحاديث في هذا الباب.')));

            return Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    // Flutter follows the app's Directionality: in Arabic,
                    // swiping from right to left advances to the next hadith.
                    itemCount: items.length,
                    onPageChanged: (index) => setState(() => _currentPage = index),
                    itemBuilder: (context, index) => _HadithReadingPage(
                      hadith: items[index],
                      book: widget.book,
                      chapterTitle: widget.title,
                      gradeLabel: _gradeLabel(items[index]),
                      onCopy: () => _copyHadith(items[index]),
                      onShare: () => _shareHadith(items[index]),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: tr('الحديث السابق'),
                          onPressed: _currentPage == 0
                              ? null
                              : () => _pageController.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text('${_currentPage + 1} / ${items.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: tr('الحديث التالي'),
                          onPressed: _currentPage >= items.length - 1
                              ? null
                              : () => _pageController.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
}

class _ArabicHadithParts {
  final String isnad;
  final String matn;
  const _ArabicHadithParts({required this.isnad, required this.matn});
}

_ArabicHadithParts? _splitArabicHadith(String source) {
  // Remove tashkeel into a parallel string while keeping offsets into the
  // original text. This lets the UI color the sanad without changing any text.
  final normalized = StringBuffer();
  final sourceOffsets = <int>[];
  var sourceOffset = 0;
  var previousWasSpace = true;
  final marks = RegExp(r'[\u064B-\u065F\u0670\u0640]');

  for (final rune in source.runes) {
    final character = String.fromCharCode(rune);
    final currentOffset = sourceOffset;
    sourceOffset += character.length;
    if (marks.hasMatch(character)) continue;
    if (RegExp(r'\s').hasMatch(character)) {
      if (!previousWasSpace && normalized.isNotEmpty) {
        normalized.write(' ');
        sourceOffsets.add(currentOffset);
        previousWasSpace = true;
      }
    } else {
      normalized.write(character);
      sourceOffsets.add(currentOffset);
      previousWasSpace = false;
    }
  }

  final plain = normalized.toString();
  const markers = <String>[
    'قال رسول الله',
    'قال النبي',
    'عن رسول الله',
    'عن النبي',
    'أن رسول الله',
    'أن النبي',
    'ان رسول الله',
    'ان النبي',
    'سمعت رسول الله',
    'سمعت النبي',
    'يقول رسول الله',
    'يقول النبي',
  ];

  var start = -1;
  for (final marker in markers) {
    final candidate = plain.indexOf(marker);
    if (candidate > 12 && (start == -1 || candidate < start)) start = candidate;
  }
  if (start < 0 || start >= sourceOffsets.length) return null;

  final originalStart = sourceOffsets[start];
  if (originalStart <= 0 || originalStart >= source.length) return null;
  final isnad = source.substring(0, originalStart).trim();
  final matn = source.substring(originalStart).trim();
  if (isnad.length < 12 || matn.length < 10) return null;
  return _ArabicHadithParts(isnad: isnad, matn: matn);
}

class _HadithReadingPage extends StatelessWidget {
  final _Hadith hadith;
  final HadithBook book;
  final String chapterTitle;
  final String gradeLabel;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  const _HadithReadingPage({
    required this.hadith,
    required this.book,
    required this.chapterTitle,
    required this.gradeLabel,
    required this.onCopy,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final arabicParts = _splitArabicHadith(hadith.arabic);
    final hadithNumber = hadith.idInBook ?? hadith.id;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 18),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: theme.dividerColor.withValues(alpha: .42)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: theme.brightness == Brightness.dark ? .08 : .035), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _HadithMetaChip(label: '${tr('حديث')} ${hadithNumber ?? '—'}', color: colors.primary),
                      if (gradeLabel.isNotEmpty) _HadithMetaChip(label: gradeLabel, color: _green),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr('نسخ الحديث'),
                  onPressed: onCopy,
                  icon: Icon(Icons.copy_all_outlined, color: appPalette.icon),
                ),
                IconButton(
                  tooltip: tr('مشاركة الحديث'),
                  onPressed: onShare,
                  icon: Icon(Icons.share_outlined, color: appPalette.icon),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(chapterTitle, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
            const Divider(height: 24),
            if (arabicParts != null) ...[
              SelectableText(
                arabicParts.isnad,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(color: _green, fontSize: 15.5, height: 1.9, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              SelectableText(
                arabicParts.matn,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? appPalette.tone(Color(0xFF9BD7B0))
                      : colors.primary,
                  fontSize: 20,
                  height: 2.0,
                ),
              ),
            ] else
              SelectableText(
                hadith.arabic,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? appPalette.tone(Color(0xFF9BD7B0))
                      : colors.primary,
                  fontSize: 20,
                  height: 2.0,
                ),
              ),
            if (hadith.narrator.trim().isNotEmpty || hadith.english.trim().isNotEmpty) ...[
              const Divider(height: 30),
              if (hadith.narrator.trim().isNotEmpty) ...[
                Text(
                  hadith.narrator.trim(),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: TextStyle(color: _green, fontWeight: FontWeight.w700, fontSize: 15, height: 1.6),
                ),
                const SizedBox(height: 8),
              ],
              if (hadith.english.trim().isNotEmpty)
                SelectableText(
                  hadith.english.trim(),
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: TextStyle(color: colors.onSurface, fontSize: 16, height: 1.65),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HadithMetaChip extends StatelessWidget {
  final String label;
  final Color color;
  const _HadithMetaChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(9)),
        child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}

class _HadithCard extends StatelessWidget {
  final _Hadith hadith;
  final HadithBook book;
  const _HadithCard({required this.hadith, required this.book});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = hadith.idInBook ?? hadith.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(book.displayTitle, style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 12))),
              Text('${tr('حديث')} ${number ?? '—'}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 13),
          SelectableText(hadith.arabic, textDirection: TextDirection.rtl, textAlign: TextAlign.justify,
              style: TextStyle(
                fontSize: 19,
                height: 2.0,
                color: theme.brightness == Brightness.dark
                    ? appPalette.tone(Color(0xFF9BD7B0))
                    : theme.colorScheme.primary,
              )),
          if (hadith.narrator.isNotEmpty || hadith.english.isNotEmpty) ...[
            const Divider(height: 24),
            if (hadith.narrator.isNotEmpty) Text(hadith.narrator, style: TextStyle(color: _green, fontSize: 12)),
            if (hadith.english.isNotEmpty) Text(hadith.english, textDirection: TextDirection.ltr,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13, height: 1.5)),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: tr('نسخ الحديث'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: '${hadith.arabic}\n\n${book.displayTitle} — حديث ${number ?? ''}'));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم نسخ الحديث'))));
              },
              icon: Icon(Icons.copy_rounded, color: appPalette.icon, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
