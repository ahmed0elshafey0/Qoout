import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_localizations.dart';

class ZakatCalculatorPage extends StatefulWidget {
  const ZakatCalculatorPage({super.key});

  @override
  State<ZakatCalculatorPage> createState() => _ZakatCalculatorPageState();
}

class _ZakatCalculatorPageState extends State<ZakatCalculatorPage> {
  final Map<String, TextEditingController> _controllers = {
    'cash': TextEditingController(),
    'savings': TextEditingController(),
    'gold': TextEditingController(),
    'silver': TextEditingController(),
    'trade': TextEditingController(),
    'receivables': TextEditingController(),
    'liabilities': TextEditingController(),
    'gold_price': TextEditingController(),
  };
  bool _hawlCompleted = false;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  double _number(String key) {
    var value = _controllers[key]!.text.trim();
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll(arabicDigits[i], '$i');
      value = value.replaceAll(persianDigits[i], '$i');
    }
    value = value.replaceAll('٬', '').replaceAll(',', '').replaceAll('٫', '.');
    return double.tryParse(value) ?? 0;
  }

  double get _totalAssets =>
      _number('cash') +
      _number('savings') +
      _number('gold') +
      _number('silver') +
      _number('trade') +
      _number('receivables');

  double get _netWealth => math.max(0.0, _totalAssets - _number('liabilities')).toDouble();
  double get _nisab => _number('gold_price') * 85;
  bool get _priceEntered => _number('gold_price') > 0;
  bool get _reachedNisab => _priceEntered && _netWealth >= _nisab;
  double get _zakatDue => _hawlCompleted && _reachedNisab ? _netWealth * 0.025 : 0;

  String _money(double value) {
    final rounded = value.isFinite ? value : 0;
    return '${rounded.toStringAsFixed(2)} ${isEnglish ? 'EGP' : 'جنيه'}';
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 18, bottom: 9),
        child: Row(children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _amountField({
    required String key,
    required String label,
    String? helper,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _controllers[key],
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.,٬٫]'))],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          suffixText: isEnglish ? 'EGP' : 'جنيه',
          filled: true,
          fillColor: Theme.of(context).colorScheme.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .45)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    );
  }

  Widget _resultRow(String label, String value, {bool highlight = false}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        Expanded(
          child: Text(label, style: TextStyle(
            color: highlight ? colors.onSurface : colors.onSurfaceVariant,
            fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
          )),
        ),
        Text(value, style: TextStyle(
          color: highlight ? colors.primary : colors.onSurface,
          fontWeight: FontWeight.w900,
          fontSize: highlight ? 17 : 14,
        )),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final meetsNisab = _reachedNisab;
    final zakat = _zakatDue;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('حاسبة الزكاة', 'Zakat calculator')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Text(
              tr(
                'أدخل قيمة الأموال والأصول التي تجب فيها الزكاة، ثم أدخل سعر جرام الذهب عيار 21 يدويًا لحساب النصاب وفق معيار 85 جرامًا. الحاسبة تقديرية وتحتاج إلى مراعاة حالتك وأحكام الزكاة ذات الصلة.',
                'Enter the value of your zakatable assets and the current 21-karat gold price to calculate the nisab using the 85-gram standard. This is an estimate; individual zakat rulings may differ.',
              ),
              style: TextStyle(color: colors.onSurface, height: 1.65, fontSize: 13),
            ),
          ),
          _sectionTitle(tr('النقود والمدخرات', 'Cash and savings'), Icons.account_balance_wallet_outlined),
          _amountField(key: 'cash', label: tr('النقود والسيولة النقدية', 'Cash on hand')),
          _amountField(key: 'savings', label: tr('الأرصدة البنكية والمدخرات', 'Bank balances and savings')),
          _sectionTitle(tr('الذهب والفضة', 'Gold and silver'), Icons.diamond_outlined),
          _amountField(
            key: 'gold',
            label: tr('القيمة الحالية للذهب الخاضع للزكاة', 'Current value of zakatable gold'),
            helper: tr('أدخل قيمته السوقية بالجنيه، وليس الوزن بالجرام.', 'Enter its current value, not its weight in grams.'),
          ),
          _amountField(
            key: 'silver',
            label: tr('القيمة الحالية للفضة الخاضعة للزكاة', 'Current value of zakatable silver'),
          ),
          _sectionTitle(tr('التجارة والاستثمارات والديون', 'Business, investments and debts'), Icons.storefront_outlined),
          _amountField(
            key: 'trade',
            label: tr('عروض التجارة والاستثمارات الزكوية', 'Trade inventory and zakatable investments'),
            helper: tr('استخدم القيمة السوقية في تاريخ حساب الزكاة.', 'Use their market value on the zakat calculation date.'),
          ),
          _amountField(
            key: 'receivables',
            label: tr('ديون مستحقة لك يُرجى تحصيلها', 'Receivables reasonably expected to be collected'),
          ),
          _amountField(
            key: 'liabilities',
            label: tr('ديون والتزامات واجبة السداد حاليًا', 'Debts and liabilities currently due'),
          ),
          _sectionTitle(tr('النصاب والحول', 'Nisab and lunar year'), Icons.account_balance_outlined),
          _amountField(
            key: 'gold_price',
            label: tr('سعر جرام الذهب عيار 21 بالجنيه', 'Current price per gram of 21K gold'),
            helper: tr('أدخل السعر الحالي بنفسك؛ لا يتم افتراض سعر تلقائي.', 'Enter the current price yourself; no live price is assumed.'),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .4)),
            ),
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('اكتمل الحول القمري على المال', 'A full lunar year has passed'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(
                tr('فعّل الاختيار عند مرور حول قمري كامل على بلوغ المال النصاب.', 'Enable this when a full lunar year has passed since the wealth reached nisab.'),
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4),
              ),
              value: _hawlCompleted,
              onChanged: (value) => setState(() => _hawlCompleted = value),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .4)),
            ),
            child: Column(children: [
              Text(tr('ملخص الحساب', 'Calculation summary'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              _resultRow(tr('إجمالي الأصول', 'Total assets'), _money(_totalAssets)),
              _resultRow(tr('الالتزامات المخصومة', 'Deductible liabilities'), _money(_number('liabilities'))),
              const Divider(height: 16),
              _resultRow(tr('صافي المال الزكوي', 'Net zakatable wealth'), _money(_netWealth), highlight: true),
              _resultRow(tr('النصاب (85 جرام ذهب عيار 21)', 'Nisab (85g of 21K gold)'), _priceEntered ? _money(_nisab) : tr('أدخل سعر الذهب', 'Enter gold price')),
              _resultRow(tr('نصاب الزكاة متحقق', 'Nisab reached'), !_priceEntered ? '—' : meetsNisab ? tr('نعم', 'Yes') : tr('لا', 'No')),
              _resultRow(tr('نسبة الزكاة', 'Zakat rate'), '2.5%'),
              const Divider(height: 16),
              _resultRow(tr('الزكاة المستحقة تقديريًا', 'Estimated zakat due'), _money(zakat), highlight: true),
              if (!_priceEntered)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('أدخل سعر الذهب عيار 21 لاحتساب النصاب.', 'Enter the 21K gold price to calculate the nisab.'), style: TextStyle(color: colors.error, fontSize: 12)),
                )
              else if (!meetsNisab)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('صافي المال أقل من النصاب المدخل.', 'Your net wealth is below the entered nisab.'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                )
              else if (!_hawlCompleted)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('لم يتم تحديد اكتمال الحول؛ لذلك لا تُظهر الحاسبة مبلغًا مستحقًا.', 'The lunar year is not marked complete, so no zakat amount is shown as due.'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                ),
            ]),
          ),
          const SizedBox(height: 14),
          Text(
            tr(
              'تنبيه: هذه الحاسبة أداة تقديرية وليست فتوى. تختلف بعض التفاصيل باختلاف المذهب والحالة، ومنها حُليّ الاستعمال، وطبيعة الاستثمارات، والديون، وكيفية تقويم عروض التجارة. راجع دار الإفتاء أو جهة علمية موثوقة عند وجود حالة خاصة.',
              'Disclaimer: This calculator is an estimate, not a fatwa. Details can differ by scholarly opinion and personal circumstances, including personal jewelry, investments, debts and business inventory. Consult a trusted qualified authority for specific cases.',
            ),
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.6),
            textAlign: TextAlign.start,
          ),
        ],
      ),
    );
  }
}
