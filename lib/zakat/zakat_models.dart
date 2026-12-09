import 'dart:math' as math;

const troyOunceGrams = 31.1034768;

double zakatNumber(String text) => parseZakatNumber(text) ?? 0;

double? parseZakatNumber(String text) {
  if (text.trim().isEmpty) return 0;
  var value = text.trim();
  const ar = '٠١٢٣٤٥٦٧٨٩', fa = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    value = value.replaceAll(ar[i], '$i').replaceAll(fa[i], '$i');
  }
  value = value.replaceAll(RegExp(r'\s|\u00a0|٬'), '').replaceAll('٫', '.');
  if (value.contains(',') && value.contains('.')) {
    value = value.lastIndexOf(',') > value.lastIndexOf('.')
        ? value.replaceAll('.', '').replaceAll(',', '.')
        : value.replaceAll(',', '');
  } else if (value.contains(',')) {
    value = RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(value)
        ? value.replaceAll(',', '')
        : value.replaceAll(',', '.');
  }
  final n = double.tryParse(value);
  return n != null && n.isFinite && n >= 0 ? n : null;
}

enum NisabStandard { egyptianGold21, pureGold24, pureSilver }

class ZakatCalculation {
  ZakatCalculation(
      {required this.cash,
      required this.savings,
      required this.trade,
      required this.receivables,
      required this.liabilities,
      required this.goldGrams,
      required this.goldKarat,
      required this.goldGramPrice,
      required this.silverGrams,
      required this.silverPurity,
      required this.silverGramPrice,
      required this.standard,
      required this.hawlCompleted}) {
    final inputs = [
      cash,
      savings,
      trade,
      receivables,
      liabilities,
      goldGrams,
      goldGramPrice,
      silverGrams,
      silverGramPrice
    ];
    if (inputs.any((v) => !v.isFinite || v < 0) ||
        goldKarat <= 0 ||
        goldKarat > 24 ||
        silverPurity <= 0 ||
        silverPurity > 1000) {
      throw ArgumentError('Invalid zakat inputs');
    }
  }
  final double cash, savings, trade, receivables, liabilities;
  final double goldGrams, goldGramPrice, silverGrams, silverGramPrice;
  final int goldKarat, silverPurity;
  final NisabStandard standard;
  final bool hawlCompleted;
  double get goldValue => goldGrams * goldGramPrice;
  double get silverValue => silverGrams * silverGramPrice;
  double get pureGoldPrice => goldGramPrice * 24 / goldKarat;
  double get pureSilverPrice => silverGramPrice * 1000 / silverPurity;
  double get nisab => switch (standard) {
        NisabStandard.egyptianGold21 => 85 * pureGoldPrice * 21 / 24,
        NisabStandard.pureGold24 => 85 * pureGoldPrice,
        NisabStandard.pureSilver => 595 * pureSilverPrice,
      };
  bool get assetsComplete =>
      (goldGrams == 0 || goldGramPrice > 0) &&
      (silverGrams == 0 || silverGramPrice > 0) && total.isFinite;
  bool get pricesComplete => assetsComplete && nisab.isFinite && nisab > 0;
  double get total =>
      cash + savings + trade + receivables + goldValue + silverValue;
  double get net => math.max(0, total - liabilities).toDouble();
  bool get reachesNisab =>
      pricesComplete && net + math.max(1e-9, nisab.abs() * 1e-12) >= nisab;
  double? get due => !pricesComplete
      ? null
      : reachesNisab && hawlCompleted
          ? net * .025
          : 0;
}

String zakatSearchText(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[\u064b-\u065f\u0670]'), '')
    .trim();

class ZakatCountry {
  const ZakatCountry(this.code, this.ar, this.en, this.currencies);
  final String code, ar, en;
  final List<String> currencies;
  String label(bool english) => english ? en : ar;
  bool matches(String query) =>
      zakatSearchText('$code $ar $en').contains(zakatSearchText(query));
}

class ZakatCurrency {
  const ZakatCurrency(this.code, this.ar, this.en, this.native, this.decimals);
  final String code, ar, en, native;
  final int decimals;
  String label(bool english) => english || ar.isEmpty ? en : ar;
  bool matches(String query) =>
      zakatSearchText('$code $ar $en $native').contains(zakatSearchText(query));
}

class ZakatCatalog {
  ZakatCatalog(this.countries, this.currencies);
  factory ZakatCatalog.fromJson(Map<String, dynamic> json) => ZakatCatalog(
      (json['countries'] as List)
          .map((v) => ZakatCountry(v['code'] as String, v['ar'] as String,
              v['en'] as String, List<String>.from(v['currencies'] as List)))
          .toList(),
      (json['currencies'] as List)
          .map((v) => ZakatCurrency(v['code'] as String, v['ar'] as String,
              v['en'] as String, v['native'] as String, v['decimals'] as int))
          .toList());
  final List<ZakatCountry> countries;
  final List<ZakatCurrency> currencies;
  ZakatCountry country(String code) =>
      countries.firstWhere((c) => c.code == code,
          orElse: () => countries.firstWhere((c) => c.code == 'EG'));
  ZakatCurrency currency(String code) =>
      currencies.firstWhere((c) => c.code == code,
          orElse: () => currencies.firstWhere((c) => c.code == 'EGP'));
}
