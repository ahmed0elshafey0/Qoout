part of '../hadith_library.dart';

class HadithSearchPage extends StatefulWidget {final HadithBook book;const HadithSearchPage({super.key,required this.book});@override State<HadithSearchPage> createState()=>_HadithSearchPageState();}

// توحيد الكتابة العربية قبل المقارنة: حذف التشكيل والتطويل وتوحيد صور الألف والهمزات.
String _normalizeArabic(String value) {
  return value.toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ؤ', 'و').replaceAll('ئ', 'ي')
      .replaceAll('ى', 'ي').replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'[^ء-ي0-9a-z\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ').trim();
}

int _editDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      current[j] = [current[j - 1] + 1, previous[j] + 1, previous[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    previous = current;
  }
  return previous[b.length];
}

bool _fuzzyArabicMatch(String text, String normalizedQuery, List<String> queryWords) {
  final normalizedText = _normalizeArabic(text);
  if (normalizedQuery.isEmpty) return false;
  if (normalizedText.contains(normalizedQuery)) return true;
  final textWords = normalizedText.split(' ').where((w) => w.isNotEmpty).toList();
  // يسمح بخطأ حرف واحد للكلمات القصيرة، وخطأين للكلمات الأطول.
  for (final q in queryWords) {
    final maxDistance = q.length >= 7 ? 2 : 1;
    final matched = textWords.any((word) {
      if ((word.length - q.length).abs() > maxDistance) return false;
      return _editDistance(word, q) <= maxDistance;
    });
    if (!matched) return false;
  }
  return true;
}

Future<List<_Hadith>> _searchHadithFiles(
  ({List<String> paths, String query, String filter}) request,
) async {
  final normalizedQuery = _normalizeArabic(request.query);
  final queryWords = normalizedQuery.split(' ').where((word) => word.isNotEmpty).toList();
  bool matchesText(String text) => _fuzzyArabicMatch(text, normalizedQuery, queryWords);
  bool matchesNumber(_Hadith hadith) =>
      '${hadith.idInBook ?? hadith.id ?? ''}'.contains(request.query);

  final results = <_Hadith>[];
  for (final path in request.paths) {
    final rows = await _readHadithFile(path);
    for (final hadith in rows) {
      final matches = switch (request.filter) {
        'نص الحديث' => matchesText(hadith.arabic) || matchesText(hadith.english),
        'الراوي' => matchesText(hadith.narrator),
        'رقم الحديث' => matchesNumber(hadith),
        _ => matchesText(hadith.arabic) || matchesText(hadith.english) ||
            matchesText(hadith.narrator) || matchesNumber(hadith),
      };
      if (matches) results.add(hadith);
    }
  }
  return results;
}

class _HadithSearchPageState extends State<HadithSearchPage> {
  final _controller = TextEditingController();
  late final Future<List<String>> _paths;
  List<_Hadith> _results = [];
  int _searchRevision = 0;
  bool _loading = false;
  String? _error;
  String _filter = 'الكل';
  final _filters = const ['الكل','نص الحديث','الراوي','رقم الحديث'];

  @override
  void initState() {
    super.initState();
    _paths = BookStorageService.instance.chapterFiles(
      group: widget.book.group,
      bookId: widget.book.id,
    );
    // Preserve the error for searches, and show it if loading the index fails.
    _paths.then<void>((_) {}, onError: (Object error, StackTrace stack) {
      if (mounted) setState(() => _error = error.toString());
    });
  }

  Future<void> _search(String query) async {
    final revision = ++_searchRevision;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = [];
        _loading = false;
        _error = null;
      });
      return;
    }
    final filter = _filter;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final paths = await _paths;
      if (!mounted || revision != _searchRevision) return;
      if (paths.isEmpty) throw StateError('No chapter JSON files were found.');
      final results = await compute(
        _searchHadithFiles,
        (paths: paths, query: trimmed, filter: filter),
        debugLabel: 'hadith.search',
      );
      if (mounted && revision == _searchRevision) {
        setState(() => _results = results);
      }
    } catch (error) {
      if (mounted && revision == _searchRevision) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && revision == _searchRevision) {
        setState(() => _loading = false);
      }
    }
  }

  @override void dispose(){_controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text('${tr('البحث في')} ${widget.book.displayTitle}')),
    body:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,16,16,8),child:TextField(
        controller:_controller,textInputAction:TextInputAction.search,onSubmitted:_search,
        decoration:InputDecoration(hintText:tr('اكتب كلمة أو رقم الحديث...'),prefixIcon:Icon(Icons.search,color: appPalette.icon),
          suffixIcon:IconButton(icon:const Icon(Icons.close),onPressed: () { _controller.clear(); _search(''); } ),
          filled:true,fillColor:Theme.of(context).colorScheme.surface,border:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:BorderSide.none)),
      )),
      SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:16),children:_filters.map((f)=>Padding(padding:const EdgeInsetsDirectional.only(end:8),child:ChoiceChip(label:Text(tr(f)),selected:_filter==f,onSelected:(_){setState(()=>_filter=f);if(_controller.text.trim().isNotEmpty)_search(_controller.text);}))).toList())),
      Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:6),child:Align(alignment:Alignment.centerRight,child:Text(tr('يتجاهل البحث التشكيل واختلافات الهمزات، ويقبل الكلمات القريبة إملائيًا.'),style:TextStyle(fontSize:11,color:Theme.of(context).colorScheme.onSurfaceVariant)))),
      if(_loading)LinearProgressIndicator(color:_green),
      if(_error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_error!)),
      Expanded(child:_results.isEmpty?Center(child:Text(_loading?tr('جارٍ البحث في أبواب الكتاب...'):tr('اكتب كلمة ثم اضغط بحثًا من لوحة المفاتيح'),style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant))):ListView.builder(padding:const EdgeInsets.all(14),itemCount:_results.length,itemBuilder:(c,i)=>_HadithCard(hadith:_results[i],book:widget.book)))
    ]));
}
