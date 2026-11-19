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

bool _fuzzyArabicMatch(String text, String query) {
  final normalizedText = _normalizeArabic(text);
  final normalizedQuery = _normalizeArabic(query);
  if (normalizedQuery.isEmpty) return false;
  if (normalizedText.contains(normalizedQuery)) return true;
  final queryWords = normalizedQuery.split(' ').where((w) => w.isNotEmpty).toList();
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

class _HadithSearchPageState extends State<HadithSearchPage>{
  final _controller=TextEditingController();
  List<String> _paths=[]; List<_Hadith> _results=[];
  bool _loading=false; bool _pathsLoaded=false; String? _error; String _filter='الكل';
  final _filters=const ['الكل','نص الحديث','الراوي','رقم الحديث'];
  @override void initState(){super.initState();_loadPaths();}
  Future<void> _loadPaths()async{try{final paths=await BookStorageService.instance.chapterFiles(group:widget.book.group,bookId:widget.book.id);if(mounted)setState(()=>_paths=paths);}catch(e){if(mounted)setState(()=>_error=e.toString());}finally{if(mounted)setState(()=>_pathsLoaded=true);}}
  Future<void> _search(String q)async{
    if(q.trim().isEmpty){setState(()=>_results=[]);return;}
    setState(()=>_loading=true);
    try{
      // انتظر اكتمال فهرس الملفات إذا بدأ البحث بسرعة بعد فتح الشاشة.
      while(!_pathsLoaded && _error==null) { await Future<void>.delayed(const Duration(milliseconds:100)); }
      if(_paths.isEmpty){if(mounted)setState(()=>_error='No chapter JSON files were found.');return;}
      final found=<_Hadith>[];
      for(final p in _paths){
        final rows=await _readHadiths(p);
        for(final h in rows){
          final match=switch(_filter){
            'نص الحديث'=>_fuzzyArabicMatch(h.arabic,q)||_fuzzyArabicMatch(h.english,q),
            'الراوي'=>_fuzzyArabicMatch(h.narrator,q),
            'رقم الحديث'=>'${h.idInBook ?? h.id ?? ''}'.contains(q.trim()),
            _=>_fuzzyArabicMatch(h.arabic,q)||_fuzzyArabicMatch(h.english,q)||_fuzzyArabicMatch(h.narrator,q)||'${h.idInBook ?? h.id ?? ''}'.contains(q.trim()),
          };
          if(match)found.add(h);
        }
      }
      if(mounted)setState(()=>_results=found);
    }catch(e){if(mounted)setState(()=>_error=e.toString());}
    finally{if(mounted)setState(()=>_loading=false);}
  }
  @override void dispose(){_controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text('${tr('البحث في')} ${widget.book.displayTitle}')),
    body:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,16,16,8),child:TextField(
        controller:_controller,textInputAction:TextInputAction.search,onSubmitted:_search,
        decoration:InputDecoration(hintText:tr('اكتب كلمة أو رقم الحديث...'),prefixIcon:Icon(Icons.search,color: appPalette.icon),
          suffixIcon:IconButton(icon:const Icon(Icons.close),onPressed:(){_controller.clear();setState(()=>_results=[]);} ),
          filled:true,fillColor:Theme.of(context).colorScheme.surface,border:OutlineInputBorder(borderRadius:BorderRadius.circular(15),borderSide:BorderSide.none)),
      )),
      SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:16),children:_filters.map((f)=>Padding(padding:const EdgeInsetsDirectional.only(end:8),child:ChoiceChip(label:Text(tr(f)),selected:_filter==f,onSelected:(_){setState(()=>_filter=f);if(_controller.text.trim().isNotEmpty)_search(_controller.text);}))).toList())),
      Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:6),child:Align(alignment:Alignment.centerRight,child:Text(tr('يتجاهل البحث التشكيل واختلافات الهمزات، ويقبل الكلمات القريبة إملائيًا.'),style:TextStyle(fontSize:11,color:Theme.of(context).colorScheme.onSurfaceVariant)))),
      if(_loading)LinearProgressIndicator(color:_green),
      if(_error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(_error!)),
      Expanded(child:_results.isEmpty?Center(child:Text(_loading?tr('جارٍ البحث في أبواب الكتاب...'):tr('اكتب كلمة ثم اضغط بحثًا من لوحة المفاتيح'),style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant))):ListView.builder(padding:const EdgeInsets.all(14),itemCount:_results.length,itemBuilder:(c,i)=>_HadithCard(hadith:_results[i],book:widget.book)))
    ]));
}
