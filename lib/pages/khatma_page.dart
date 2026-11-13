import 'package:flutter/material.dart';
import '../qoout_prefs.dart';

class KhatmaPage extends StatefulWidget {
  const KhatmaPage({super.key});

  @override
  State<KhatmaPage> createState() => _KhatmaPageState();
}

class _KhatmaPageState extends State<KhatmaPage> {
  static const int _totalPages = 604;
  int _currentPage = 1;
  int _completedKhatmas = 0;
  bool _loading = true;
  final TextEditingController _pageController = TextEditingController();

  bool get _en => Localizations.localeOf(context).languageCode == 'en';
  double get _progress => _currentPage / _totalPages;
  int get _juz => ((_currentPage - 1) ~/ 20) + 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await QoootPrefs.instance();
    if (!mounted) return;
    setState(() {
      _currentPage = (prefs.getInt('qoout_khatma_current_page') ?? 1).clamp(1, _totalPages);
      _completedKhatmas = prefs.getInt('qoout_khatma_completed_count') ?? 0;
      _pageController.text = '$_currentPage';
      _loading = false;
    });
  }

  Future<void> _save() async {
    final page = int.tryParse(_pageController.text.trim());
    if (page == null || page < 1 || page > _totalPages) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_en ? 'Enter a page from 1 to 604.' : 'أدخل رقم صفحة من 1 إلى 604.')));
      return;
    }
    final prefs = await QoootPrefs.instance();
    await prefs.setInt('qoout_khatma_current_page', page);
    if (!mounted) return;
    setState(() => _currentPage = page);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_en ? 'Your progress has been saved.' : 'تم حفظ تقدم الختمة.')));
  }

  Future<void> _addPages(int count) async {
    final next = _currentPage + count;
    final prefs = await QoootPrefs.instance();
    if (next > _totalPages) {
      final completed = _completedKhatmas + 1;
      await prefs.setInt('qoout_khatma_completed_count', completed);
      await prefs.setInt('qoout_khatma_current_page', 1);
      if (!mounted) return;
      setState(() {
        _completedKhatmas = completed;
        _currentPage = 1;
        _pageController.text = '1';
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_en ? 'Congratulations! You completed a khatma.' : 'ما شاء الله! أتممت ختمة جديدة، تقبل الله منك.')));
      return;
    }
    await prefs.setInt('qoout_khatma_current_page', next);
    if (!mounted) return;
    setState(() {
      _currentPage = next;
      _pageController.text = '$next';
    });
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(_en ? 'Start a new khatma?' : 'بدء ختمة جديدة؟'),
      content: Text(_en ? 'Your current progress will return to page 1. Completed khatmas will remain saved.' : 'سيعود تقدمك الحالي إلى الصفحة الأولى، مع الاحتفاظ بعدد الختمات المكتملة.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(_en ? 'Cancel' : 'إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(_en ? 'Start' : 'ابدأ')),
      ],
    ));
    if (ok != true) return;
    final prefs = await QoootPrefs.instance();
    await prefs.setInt('qoout_khatma_current_page', 1);
    if (!mounted) return;
    setState(() { _currentPage = 1; _pageController.text = '1'; });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: Text(_en ? 'Quran Khatma' : 'الختمة')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF00311E), Color(0xFF166A45)], begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.menu_book_rounded, color: Color(0xFFE8D5A6), size: 30),
              const SizedBox(width: 10),
              Expanded(child: Text(_en ? 'Your Quran journey' : 'رحلتك مع القرآن الكريم', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 22),
            Text('${(_progress * 100).clamp(0, 100).toStringAsFixed(1)}%', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: _progress, minHeight: 11, backgroundColor: Colors.white24, color: const Color(0xFFE8D5A6))),
            const SizedBox(height: 13),
            Text(_en ? 'Page $_currentPage of $_totalPages' : 'الصفحة $_currentPage من $_totalPages', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(_en ? 'Juz $_juz of 30' : 'الجزء $_juz من 30', style: TextStyle(color: Colors.white.withValues(alpha: .82))),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _statCard(context, _en ? 'Completed khatmas' : 'الختمات المكتملة', '$_completedKhatmas', Icons.workspace_premium_outlined)),
          const SizedBox(width: 12),
          Expanded(child: _statCard(context, _en ? 'Remaining pages' : 'الصفحات المتبقية', '${_totalPages - _currentPage}', Icons.auto_stories_outlined)),
        ]),
        const SizedBox(height: 22),
        Text(_en ? 'Update your reading position' : 'حدّث موضع قراءتك', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 8),
        Text(_en ? 'Enter the page number you reached in the standard 604-page Madinah Mushaf.' : 'اكتب رقم الصفحة التي وصلت إليها في مصحف المدينة ذي 604 صفحات.', style: TextStyle(color: colors.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: _pageController, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _en ? 'Current page' : 'رقم الصفحة الحالية', border: const OutlineInputBorder(), suffixText: '/ 604'))),
          const SizedBox(width: 10),
          FilledButton(onPressed: _save, style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17)), child: Text(_en ? 'Save' : 'حفظ')),
        ]),
        const SizedBox(height: 18),
        Text(_en ? 'Quick progress' : 'تحديث سريع', style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Wrap(spacing: 9, runSpacing: 9, children: [
          _quickButton(context, '+1 ${_en ? 'page' : 'صفحة'}', () => _addPages(1)),
          _quickButton(context, '+5 ${_en ? 'pages' : 'صفحات'}', () => _addPages(5)),
          _quickButton(context, '+10 ${_en ? 'pages' : 'صفحات'}', () => _addPages(10)),
          _quickButton(context, '+1 ${_en ? 'juz' : 'جزء'}', () => _addPages(20)),
        ]),
        const SizedBox(height: 20),
        OutlinedButton.icon(onPressed: _reset, icon: const Icon(Icons.restart_alt_rounded), label: Text(_en ? 'Start a new khatma' : 'بدء ختمة جديدة')),
        const SizedBox(height: 12),
        Text(_en ? 'Your progress is saved on this device.' : 'يتم حفظ تقدمك على هذا الجهاز.', textAlign: TextAlign.center, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
      ]),
    );
  }

  Widget _statCard(BuildContext context, String title, String value, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .3))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: colors.primary), const SizedBox(height: 9), Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)), Text(title, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12))]));
  }

  Widget _quickButton(BuildContext context, String label, VoidCallback onPressed) => OutlinedButton(onPressed: onPressed, child: Text(label));
}
