import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/zakat/zakat_models.dart';
import 'package:qoout/zakat/zakat_market.dart';

Map<String, dynamic> zakatTestJson(Uri uri) {
  if (uri.path.endsWith('/XAU')) {
    return {
      'symbol': 'XAU',
      'currency': 'USD',
      'price': 3110.34768,
      'updatedAt': '2026-11-13T12:00:00Z'
    };
  }
  if (uri.path.endsWith('/XAG')) {
    return {
      'symbol': 'XAG',
      'currency': 'USD',
      'price': 31.1034768,
      'updatedAt': '2026-11-13T12:00:00Z'
    };
  }
  return {
    'date': '2026-11-13',
    'usd': {
      'usd': 1,
      'egp': 50,
      'eur': .9,
      'sar': 3.75,
      'kwd': .3,
      'jpy': 150,
      'xau': 1 / 3110.34768,
      'xag': 1 / 31.1034768
    }
  };
}

ZakatCatalog zakatTestCatalog() => ZakatCatalog.fromJson(
    jsonDecode(File('assets/zakat/catalog.json').readAsStringSync())
        as Map<String, dynamic>);
ZakatCalculation calculation(
        {double cash = 0,
        double goldGrams = 0,
        int karat = 21,
        double goldPrice = 87.5,
        double silverGrams = 0,
        int purity = 1000,
        double silverPrice = 1,
        double debt = 0,
        NisabStandard standard = NisabStandard.egyptianGold21,
        bool hawl = true}) =>
    ZakatCalculation(
        cash: cash,
        savings: 0,
        trade: 0,
        receivables: 0,
        liabilities: debt,
        goldGrams: goldGrams,
        goldKarat: karat,
        goldGramPrice: goldPrice,
        silverGrams: silverGrams,
        silverPurity: purity,
        silverGramPrice: silverPrice,
        standard: standard,
        hawlCompleted: hawl);

void main() {
  test('malformed amount is distinct from a blank or explicit zero', () {
    expect(parseZakatNumber('١٠٠٫٥٫٢'), isNull);
    expect(parseZakatNumber('١٠٠٫٥'), 100.5);
    expect(parseZakatNumber(''), 0);
    expect(parseZakatNumber('٠'), 0);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Arabic, Persian and international numeric input', () {
    for (final text in [
      '١٬٢٣٤٫٥٦',
      '۱٬۲۳۴٫۵۶',
      '1,234.56',
      '1.234,56',
      '1 234,56'
    ]) {
      expect(zakatNumber(text), closeTo(1234.56, .00001));
    }
    expect(zakatNumber('12,5'), 12.5);
    expect(zakatNumber('1,000'), 1000);
    for (final value in ['-10', 'Infinity', 'NaN', '1e999', 'nonsense']) {
      expect(zakatNumber(value), 0);
    }
  });
  test('metal weights, selected purity and all three nisab standards', () {
    expect(calculation(goldGrams: 10).goldValue, 875);
    expect(calculation(goldGrams: 10, goldPrice: 100).goldValue, 1000);
    expect(calculation().nisab, 7437.5);
    expect(calculation(standard: NisabStandard.pureGold24).nisab, 8500);
    expect(calculation(standard: NisabStandard.pureSilver).nisab, 595);
    expect(
        calculation(
                purity: 925,
                silverPrice: .925,
                standard: NisabStandard.pureSilver)
            .nisab,
        closeTo(595, 1e-8));
    expect(calculation(karat: 24, goldPrice: 100).nisab, 7437.5);
  });
  test('exact nisab, debts, lunar year and rate boundaries', () {
    expect(calculation(goldGrams: 85).reachesNisab, isTrue);
    expect(calculation(goldGrams: 84).due, 0);
    expect(calculation(cash: 10000).due, 250);
    expect(calculation(cash: 10000, debt: 1000).due, 225);
    expect(calculation(cash: 10000, debt: 20000).net, 0);
    expect(calculation(cash: 10000, hawl: false).due, 0);
  });
  test('missing required prices cannot produce a false zero obligation', () {
    expect(calculation(cash: 10000, goldPrice: 0).due, isNull);
    expect(calculation(cash: 10000, goldPrice: 0).assetsComplete, isTrue);
    expect(calculation(cash: 1e308, goldGrams: 1e308).due, isNull);
    expect(calculation(cash: 10000, goldPrice: 1e308).due, isNull);
    expect(
        calculation(cash: 10000, silverGrams: 5, silverPrice: 0).due, isNull);
    expect(calculation(cash: 10000, silverPrice: 0).due, 250);
    expect(
        calculation(
                cash: 1000, goldPrice: 0, standard: NisabStandard.pureSilver)
            .due,
        25);
    expect(() => calculation(cash: -1), throwsArgumentError);
    expect(() => calculation(karat: 25), throwsArgumentError);
    expect(() => calculation(purity: 0), throwsArgumentError);
  });
  test('offline catalog pairs every country with supported fiat currencies',
      () {
    final c = zakatTestCatalog();
    expect(c.countries.length, greaterThan(240));
    expect(c.currencies.length, greaterThan(140));
    for (final country in c.countries) {
      expect(country.currencies, isNotEmpty);
      for (final currency in country.currencies) {
        expect(c.currencies.any((v) => v.code == currency), isTrue);
      }
    }
    expect(c.country('EG').currencies.first, 'EGP');
    expect(c.country('US').currencies.first, 'USD');
    expect(c.country('SA').currencies.first, 'SAR');
    expect(c.country('EG').matches('مصر'), isTrue);
    expect(c.country('US').matches('united states'), isTrue);
    expect(c.currency('USD').matches('دولار'), isTrue);
    expect(c.currency('KWD').decimals, 3);
    expect(c.currency('JPY').decimals, 0);
  });
  test('spot ounces convert to pure grams and currency amounts', () async {
    final service =
        ZakatMarketService(fetchJson: (u) async => zakatTestJson(u));
    final s = (await service.refresh()).snapshot;
    expect(s.gramPrice('USD', goldMetal: true), closeTo(100, 1e-10));
    expect(s.gramPrice('EGP', goldMetal: true), closeTo(5000, 1e-8));
    expect(s.gramPrice('EUR', goldMetal: false), closeTo(.9, 1e-9));
    expect(s.conversion('EGP', 'USD'), .02);
    expect(s.conversion('USD', 'EGP'), 50);
    expect(s.conversion('MISSING', 'USD'), isNull);
  });
  test('recent cache and request deduplication prevent repeated API calls',
      () async {
    var count = 0;
    final gate = Completer<void>();
    final service = ZakatMarketService(fetchJson: (u) async {
      count++;
      await gate.future;
      return zakatTestJson(u);
    });
    final first = service.refresh(), second = service.refresh();
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await Future.wait([first, second]);
    expect(count, 3);
    final cached = await service.refresh(force: true);
    expect(cached.usedCache, isTrue);
    expect(count, 3);
    expect((await service.loadCached())!.rates['egp'], 50);
  });
  test('offline failure retains timestamps and prices from the last good cache',
      () async {
    final success =
        ZakatMarketService(fetchJson: (u) async => zakatTestJson(u));
    final s = (await success.refresh()).snapshot;
    final old = ZakatMarketSnapshot(
        gold: s.gold,
        silver: s.silver,
        rates: s.rates,
        fxDate: s.fxDate,
        fetchedAt: DateTime.now().toUtc().subtract(const Duration(days: 2)));
    (await SharedPreferences.getInstance())
        .setString(ZakatMarketService.cacheKey, jsonEncode(old.toJson()));
    final offline = ZakatMarketService(
        fetchJson: (_) async => throw const SocketException('offline'));
    final result = await offline.refresh();
    expect(result.failed, isTrue);
    expect(result.snapshot.gold!.updatedAt, s.gold!.updatedAt);
    expect(result.snapshot.fetchedAt, old.fetchedAt);
    expect(
        result.snapshot.gramPrice('EGP', goldMetal: true), closeTo(5000, 1e-8));
  });
  test('independent FX CDN fallback and daily metal fallback use correct units',
      () async {
    final urls = <String>[];
    final service = ZakatMarketService(fetchJson: (u) async {
      urls.add(u.toString());
      if (u.host != 'latest.currency-api.pages.dev') {
        throw const SocketException('unavailable');
      }
      return zakatTestJson(u);
    });
    final s = (await service.refresh()).snapshot;
    expect(
        urls.any((u) => u.contains('latest.currency-api.pages.dev')), isTrue);
    expect(s.gold!.source, contains('daily'));
    expect(s.gramPrice('USD', goldMetal: true), closeTo(100, 1e-8));
    expect(s.gramPrice('USD', goldMetal: false), closeTo(1, 1e-8));
  });
  test('invalid network payloads do not become financial prices', () async {
    final s = (await ZakatMarketService(
            fetchJson: (u) async => u.path.contains('/price/')
                ? {'symbol': 'WRONG', 'price': -10, 'updatedAt': 'bad'}
                : {
                    'usd': {'usd': 2},
                    'date': 'bad'
                  }).refresh())
        .snapshot;
    expect(s.gold, isNull);
    expect(s.silver, isNull);
    expect(s.gramPrice('EGP', goldMetal: true), isNull);
  });
}
