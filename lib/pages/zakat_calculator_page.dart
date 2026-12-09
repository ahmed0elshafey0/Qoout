import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import 'package:flutter/services.dart';

import '../app_localizations.dart';
import '../app_palette.dart';
import '../qoout_prefs.dart';
import '../zakat/zakat_market.dart';
import '../zakat/zakat_models.dart';
import '../zakat/zakat_picker.dart';

class ZakatCalculatorPage extends StatefulWidget {
  const ZakatCalculatorPage({super.key, this.catalog, this.market});
  final ZakatCatalog? catalog;
  final ZakatMarketService? market;
  @override
  State<ZakatCalculatorPage> createState() => _ZakatCalculatorPageState();
}

class _ZakatCalculatorPageState extends State<ZakatCalculatorPage> {
  static const moneyKeys = [
    'cash',
    'savings',
    'trade',
    'receivables',
    'liabilities',
  ];
  static const karats = [24, 22, 21, 18, 14, 12, 9];
  static const purities = [1000, 999, 925, 900, 800];
  final _controllers = <String, TextEditingController>{
    for (final key in [
      ...moneyKeys,
      'gold_grams',
      'silver_grams',
      'gold_price',
      'silver_price',
    ])
      key: TextEditingController(),
  };
  ZakatCatalog? _catalog;
  ZakatMarketSnapshot _snapshot = const ZakatMarketSnapshot();
  String _country = 'EG', _currency = 'EGP';
  int _karat = 21, _purity = 1000, _goldRevision = 0, _silverRevision = 0;
  NisabStandard _standard = NisabStandard.egyptianGold21;
  bool _loading = true, _refreshing = false, _changingCurrency = false;
  bool _manualGold = false, _manualSilver = false, _hawl = false;
  String? _loadError, _quoteNotice;
  ZakatMarketService get _market => widget.market ?? ZakatMarketService.shared;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _invalidAmount => _controllers.values.any((c) => parseZakatNumber(c.text) == null);

  double _number(String key) => zakatNumber(_controllers[key]!.text);
  void _setNumber(String key, double? value) =>
      _controllers[key]!.text = value == null
          ? ''
          : value.toStringAsFixed(8).replaceFirst(RegExp(r'\.?0+$'), '');

  Future<void> _load() async {
    try {
      final catalog = widget.catalog ??
          ZakatCatalog.fromJson(
            jsonDecode(await rootBundle.loadString('assets/zakat/catalog.json'))
                as Map<String, dynamic>,
          );
      final prefs = await QoootPrefs.instance();
      final cached = await _market.loadCached();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _country =
            catalog.country(prefs.getString('zakat_country_v1') ?? 'EG').code;
        _currency = catalog
            .currency(
              prefs.getString('zakat_currency_v1') ??
                  catalog.country(_country).currencies.first,
            )
            .code;
        final k = prefs.getInt('zakat_gold_karat_v1'),
            p = prefs.getInt('zakat_silver_purity_v1');
        if (karats.contains(k)) _karat = k!;
        if (purities.contains(p)) _purity = p!;
        _standard = NisabStandard.values.firstWhere(
          (v) => v.name == prefs.getString('zakat_nisab_v1'),
          orElse: () => NisabStandard.egyptianGold21,
        );
        _snapshot = cached ?? const ZakatMarketSnapshot();
        _applyPrices();
        _loading = false;
      });
      unawaited(_refresh());
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = tr('تعذّر فتح الحاسبة.', 'Unable to open calculator.');
        });
      }
    }
  }

  void _applyPrices({bool gold = true, bool silver = true}) {
    final g = _snapshot.gramPrice(_currency, goldMetal: true);
    final s = _snapshot.gramPrice(_currency, goldMetal: false);
    if (gold && g != null) {
      _setNumber('gold_price', g * _karat / 24);
      _manualGold = false;
    }
    if (silver && s != null) {
      _setNumber('silver_price', s * _purity / 1000);
      _manualSilver = false;
    }
  }

  Future<void> _refresh({
    bool force = false,
    bool replaceManual = false,
  }) async {
    if (_refreshing) return;
    final goldRevision = _goldRevision, silverRevision = _silverRevision;
    setState(() => _refreshing = true);
    final result = await _market.refresh(force: force);
    if (!mounted) return;
    setState(() {
      _snapshot = result.snapshot;
      _applyPrices(
        gold: goldRevision == _goldRevision && (!_manualGold || replaceManual),
        silver: silverRevision == _silverRevision &&
            (!_manualSilver || replaceManual),
      );
      _quoteNotice = result.failed
          ? tr(
              'تعذّر تحديث بعض الأسعار. تظهر آخر بيانات محفوظة إن وُجدت؛ يمكنك إدخال الأسعار يدويًا.',
              'Some prices could not refresh. Cached data is shown when available; you can enter prices manually.',
            )
          : null;
      _refreshing = false;
    });
  }

  Future<void> _saveChoices() async {
    final prefs = await QoootPrefs.instance();
    await prefs.setString('zakat_country_v1', _country);
    await prefs.setString('zakat_currency_v1', _currency);
    await prefs.setInt('zakat_gold_karat_v1', _karat);
    await prefs.setInt('zakat_silver_purity_v1', _purity);
    await prefs.setString('zakat_nisab_v1', _standard.name);
  }

  Future<bool> _changeCurrency(String currency) async {
    if (_currency == currency) return true;
    if (_changingCurrency || _invalidAmount) return false;
    setState(() => _changingCurrency = true);
    final hasMoney = moneyKeys.any((k) => _number(k) > 0) ||
        (_manualGold && _number('gold_price') > 0) ||
        (_manualSilver && _number('silver_price') > 0);
    var factor = _snapshot.conversion(_currency, currency);
    if (hasMoney && factor == null) {
      final fetched = await _market.refresh();
      if (!mounted) return false;
      _snapshot = fetched.snapshot;
      factor = _snapshot.conversion(_currency, currency);
    }
    if (!mounted) return false;
    if (hasMoney && factor == null) {
      setState(() => _changingCurrency = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'يلزم سعر صرف لتحويل المبالغ المكتوبة. تعذّر جلبه؛ احتُفظ بالعملة والأرقام الحالية.',
              'An exchange rate is needed to convert entered amounts. Your current currency and amounts were kept.',
            ),
          ),
        ),
      );
      return false;
    }
    setState(() {
      if (factor != null) {
        for (final key in [...moneyKeys, 'gold_price', 'silver_price']) {
          if (_controllers[key]!.text.isNotEmpty) {
            _setNumber(key, _number(key) * factor);
          }
        }
      } else {
        _controllers['gold_price']!.clear();
        _controllers['silver_price']!.clear();
      }
      _currency = currency;
      if (_manualGold) ++_goldRevision;
      if (_manualSilver) ++_silverRevision;
      _applyPrices(gold: !_manualGold, silver: !_manualSilver);
      _changingCurrency = false;
    });
    return true;
  }

  Future<void> _pickCountry() async {
    final catalog = _catalog!;
    final value = await showZakatChoice(
      context,
      title: tr('اختيار الدولة', 'Choose country'),
      values: catalog.countries,
      selected: catalog.country(_country),
      label: (v) => v.label(isEnglish),
      detail: (v) => '${v.code} · ${v.currencies.join(' / ')}',
      matches: (v, q) => v.matches(q),
    );
    if (!mounted || value == null) return;
    if (!await _changeCurrency(value.currencies.first) || !mounted) return;
    setState(() => _country = value.code);
    await _saveChoices();
  }

  Future<void> _pickCurrency() async {
    final catalog = _catalog!;
    final value = await showZakatChoice(
      context,
      title: tr('اختيار العملة', 'Choose currency'),
      values: catalog.currencies,
      selected: catalog.currency(_currency),
      label: (v) => '${v.code} — ${v.label(isEnglish)}',
      detail: (v) => v.native,
      matches: (v, q) => v.matches(q),
    );
    if (!mounted || value == null) return;
    if (await _changeCurrency(value.code)) await _saveChoices();
  }

  ZakatCalculation get _calculation => ZakatCalculation(
        cash: _number('cash'),
        savings: _number('savings'),
        trade: _number('trade'),
        receivables: _number('receivables'),
        liabilities: _number('liabilities'),
        goldGrams: _number('gold_grams'),
        goldKarat: _karat,
        goldGramPrice: _number('gold_price'),
        silverGrams: _number('silver_grams'),
        silverPurity: _purity,
        silverGramPrice: _number('silver_price'),
        standard: _standard,
        hawlCompleted: _hawl,
      );
  String _money(double value) =>
      '${value.toStringAsFixed(_catalog!.currency(_currency).decimals.clamp(0, 4))} $_currency';
  String _date(DateTime? value) {
    if (value == null) return '—';
    final t = value.toLocal();
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  String _day(DateTime value) =>
      value.toUtc().toIso8601String().substring(0, 10);
  String _spotSource(MetalSpot? spot, bool manual) {
    if (manual) return tr('سعر معدل يدويًا', 'Manually edited price');
    if (spot == null) return '—';
    return '${spot.source} · ${spot.source.contains('daily') ? _day(spot.updatedAt) : _date(spot.updatedAt)}';
  }

  String _nisabLabel(NisabStandard s) => switch (s) {
        NisabStandard.egyptianGold21 => tr(
            '٨٥ جم ذهب عيار ٢١ — الإفتاء المصرية',
            '85g of 21K gold — Egyptian Dar al-Ifta',
          ),
        NisabStandard.pureGold24 => tr(
            '٨٥ جم ذهب خالص عيار ٢٤',
            '85g of pure 24K gold',
          ),
        NisabStandard.pureSilver =>
          tr('٥٩٥ جم فضة خالصة', '595g of pure silver'),
      };
  Widget _section(String text, IconData icon) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Row(
          children: [
            Icon(icon, size: 21, color: appPalette.icon),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
      );
  Widget _amount(
    String key,
    String label, {
    bool grams = false,
    bool price = false,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          key: ValueKey('zakat_$key'),
          controller: _controllers[key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            LengthLimitingTextInputFormatter(32),
            FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.,٬٫\s]')),
          ],
          onChanged: (_) => setState(() {
            if (key == 'gold_price') {
              ++_goldRevision;
              _manualGold = true;
            }
            if (key == 'silver_price') {
              ++_silverRevision;
              _manualSilver = true;
            }
          }),
          decoration: InputDecoration(
            labelText: label,
            errorText: parseZakatNumber(_controllers[key]!.text) == null
                ? tr('أدخل رقمًا صحيح الصياغة', 'Enter a valid amount') : null,
            suffixText: grams
                ? tr('جم', 'g')
                : price
                    ? '$_currency/${tr('جرام', 'g')}'
                    : _currency,
            filled: false,
            fillColor: Colors.transparent,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
          ),
        ),
      );
  Widget _row(String label, String value, {bool highlight = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: highlight ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: Text(
                value,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color:
                      highlight ? Theme.of(context).colorScheme.primary : null,
                ),
              ),
            ),
          ],
        ),
      );
  Widget _card(List<Widget> children) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('حاسبة الزكاة', 'Zakat calculator'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('حاسبة الزكاة', 'Zakat calculator'))),
        body: Center(child: Text(_loadError!)),
      );
    }
    final colors = Theme.of(context).colorScheme, result = _calculation;
    final goldSource = _spotSource(_snapshot.gold, _manualGold);
    final silverSource = _spotSource(_snapshot.silver, _manualSilver);
    return Scaffold(
      appBar: AppBar(title: Text(tr('حاسبة الزكاة', 'Zakat calculator'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
        children: [
          _card([
            ListTile(
              key: const ValueKey('zakat_country'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.public, color: appPalette.icon),
              title: Text(tr('الدولة', 'Country')),
              subtitle: Text(_catalog!.country(_country).label(isEnglish)),
              trailing: const Icon(Icons.search),
              onTap: _changingCurrency ? null : _pickCountry,
            ),
            ListTile(
              key: const ValueKey('zakat_currency'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.payments_outlined, color: appPalette.icon),
              title: Text(tr('العملة', 'Currency')),
              subtitle: Text(
                '$_currency — ${_catalog!.currency(_currency).label(isEnglish)}',
              ),
              trailing: const Icon(Icons.search),
              onTap: _changingCurrency ? null : _pickCurrency,
            ),
            if (_changingCurrency) const LinearProgressIndicator(),
            Text(
              tr(
                'عند تغيير العملة، تُحوّل المبالغ المكتوبة بسعر الصرف المتاح.',
                'Changing currency converts entered amounts using the available exchange rate.',
              ),
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
            Text(
              tr(
                'السعر التلقائي استرشادي للمعدن عالميًا محوّلًا إلى العملة المختارة، دون مصنعية أو ضرائب. يمكنك تعديل السعرين يدويًا.',
                'Automatic prices are global metal spot estimates converted to your currency, excluding dealer premiums and taxes. Both prices are editable.',
              ),
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                height: 1.6,
              ),
            ),
            TextButton.icon(
              onPressed: _refreshing
                  ? null
                  : () => _refresh(force: true, replaceManual: true),
              icon: _refreshing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(
                tr(
                  'تحديث أسعار المعادن والصرف',
                  'Refresh metal and exchange prices',
                ),
              ),
            ),
            if (_snapshot.fxDate != null)
              Text(
                '${tr('تاريخ سعر الصرف', 'Exchange rate date')}: ${_day(_snapshot.fxDate!)}',
                style: const TextStyle(fontSize: 11),
              ),
            if (_quoteNotice != null)
              Text(
                _quoteNotice!,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
          ]),
          _section(
            tr('النقود والمدخرات', 'Cash and savings'),
            Icons.account_balance_wallet_outlined,
          ),
          _amount('cash', tr('النقود والسيولة النقدية', 'Cash on hand')),
          _amount(
            'savings',
            tr('الأرصدة البنكية والمدخرات', 'Bank balances and savings'),
          ),
          _section(tr('الذهب', 'Gold'), Icons.diamond_outlined),
          _card([
            DropdownButtonFormField<int>(
              key: const ValueKey('zakat_karat'),
              initialValue: _karat,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('عيار الذهب', 'Gold karat'),
              ),
              items: karats
                  .map(
                    (k) => DropdownMenuItem(
                      value: k,
                      child: Text('${tr('عيار', 'Karat')} $k'),
                    ),
                  )
                  .toList(),
              onChanged: (k) {
                if (k == null) return;
                setState(() {
                  final pure = _number('gold_price') * 24 / _karat;
                  _karat = k;
                  if (_manualGold) ++_goldRevision;
                  _setNumber('gold_price', pure > 0 ? pure * k / 24 : null);
                });
                unawaited(_saveChoices());
              },
            ),
            const SizedBox(height: 18),
            _amount(
              'gold_grams',
              tr('وزن الذهب الخاضع للزكاة', 'Weight of zakatable gold'),
              grams: true,
            ),
            _amount(
              'gold_price',
              '${tr('سعر جرام الذهب عيار', 'Gold price per gram — karat')} $_karat',
              price: true,
            ),
            Text(
              goldSource,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
            _row(
              tr('قيمة الذهب تلقائيًا', 'Calculated gold value'),
              result.goldGrams > 0 && result.goldGramPrice <= 0
                  ? '—'
                  : _money(result.goldValue),
              highlight: true,
            ),
          ]),
          _section(tr('الفضة', 'Silver'), Icons.diamond_outlined),
          _card([
            DropdownButtonFormField<int>(
              key: const ValueKey('zakat_purity'),
              initialValue: _purity,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('نقاوة الفضة', 'Silver purity'),
              ),
              items: purities
                  .map(
                    (p) => DropdownMenuItem(
                      value: p,
                      child: Text(p == 1000 ? tr('خالص', 'Pure') : '$p/1000'),
                    ),
                  )
                  .toList(),
              onChanged: (p) {
                if (p == null) return;
                setState(() {
                  final pure = _number('silver_price') * 1000 / _purity;
                  _purity = p;
                  if (_manualSilver) ++_silverRevision;
                  _setNumber('silver_price', pure > 0 ? pure * p / 1000 : null);
                });
                unawaited(_saveChoices());
              },
            ),
            const SizedBox(height: 18),
            _amount(
              'silver_grams',
              tr('وزن الفضة الخاضعة للزكاة', 'Weight of zakatable silver'),
              grams: true,
            ),
            _amount(
              'silver_price',
              tr(
                'سعر جرام الفضة بالنقاوة المحددة',
                'Silver price per gram at selected purity',
              ),
              price: true,
            ),
            Text(
              silverSource,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
            _row(
              tr('قيمة الفضة تلقائيًا', 'Calculated silver value'),
              result.silverGrams > 0 && result.silverGramPrice <= 0
                  ? '—'
                  : _money(result.silverValue),
              highlight: true,
            ),
          ]),
          _section(
            tr('التجارة والديون', 'Business and debts'),
            Icons.storefront_outlined,
          ),
          _amount(
            'trade',
            tr(
              'عروض التجارة والاستثمارات الزكوية',
              'Zakatable trade and investments',
            ),
          ),
          _amount(
            'receivables',
            tr('ديون لك يُرجى تحصيلها', 'Collectible receivables'),
          ),
          _amount(
            'liabilities',
            tr('التزامات واجبة السداد حاليًا', 'Liabilities currently due'),
          ),
          _section(
            tr('النصاب والحول', 'Nisab and lunar year'),
            Icons.account_balance_outlined,
          ),
          _card([
            DropdownButtonFormField<NisabStandard>(
              key: const ValueKey('zakat_nisab'),
              initialValue: _standard,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('معيار النصاب', 'Nisab standard'),
              ),
              items: NisabStandard.values
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(
                        _nisabLabel(s),
                        maxLines: 2,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (s) {
                if (s != null) {
                  setState(() => _standard = s);
                  unawaited(_saveChoices());
                }
              },
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _hawl,
              title: Text(
                tr(
                  'اكتمل الحول القمري على المال',
                  'A full lunar year has passed',
                ),
              ),
              onChanged: (v) => setState(() => _hawl = v),
            ),
          ]),
          _section(
            tr('ملخص الحساب', 'Calculation summary'),
            Icons.calculate_outlined,
          ),
          if (_invalidAmount)
            Text(tr('صحح المبالغ الموضحة لعرض النتيجة.', 'Correct the marked amounts to see the result.'))
          else _card([
            _row(
              tr('إجمالي الأصول', 'Total assets'),
              result.assetsComplete ? _money(result.total) : '—',
            ),
            _row(
              tr('الالتزامات المخصومة', 'Deductible liabilities'),
              _money(result.liabilities),
            ),
            _row(
              tr('صافي المال الزكوي', 'Net zakatable wealth'),
              result.assetsComplete ? _money(result.net) : '—',
              highlight: true,
            ),
            _row(
              tr('قيمة النصاب المختار', 'Selected nisab'),
              result.nisab.isFinite && result.nisab > 0
                  ? _money(result.nisab)
                  : '—',
            ),
            _row(
              tr('بلغ النصاب', 'Nisab reached'),
              !result.pricesComplete
                  ? '—'
                  : result.reachesNisab
                      ? tr('نعم', 'Yes')
                      : tr('لا', 'No'),
            ),
            _row(tr('نسبة الزكاة', 'Zakat rate'), '2.5%'),
            const Divider(),
            _row(
              tr('الزكاة المستحقة تقديريًا', 'Estimated zakat due'),
              result.due == null ? '—' : _money(result.due!),
              highlight: true,
            ),
            if (!result.pricesComplete)
              Text(
                tr(
                  'أكمل أسعار المعادن اللازمة لحساب القيم والنصاب.',
                  'Enter the required metal prices to calculate assets and nisab.',
                ),
                style: TextStyle(color: colors.error),
              ),
            if (result.reachesNisab && !_hawl)
              Text(
                tr(
                  'لم يتم تحديد اكتمال الحول القمري.',
                  'The lunar year is not marked complete.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
          ]),
          const SizedBox(height: 18),
          Text(
            tr(
              'الحاسبة تقديرية وليست فتوى. اختر معيار النصاب المناسب، وأدخل الأموال والذهب والفضة الخاضعة للزكاة فقط. قد تختلف أحكام حُليّ الاستعمال والديون والاستثمارات حسب الحالة والجهة الشرعية.',
              'This is an estimate, not a fatwa. Choose the appropriate nisab standard and include zakatable assets only. Jewelry, debts and investments may require individual guidance.',
            ),
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 11,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
