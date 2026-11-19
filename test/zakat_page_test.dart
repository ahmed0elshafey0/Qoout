import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/app_localizations.dart';
import 'package:qoout/pages/zakat_calculator_page.dart';
import 'package:qoout/zakat/zakat_market.dart';
import 'package:qoout/zakat/zakat_models.dart';
import 'zakat_test.dart' show zakatTestCatalog, zakatTestJson;

Finder field(String key) => find.byKey(ValueKey('zakat_$key'));
Future<void> show(WidgetTester tester, ZakatMarketService market,
    {bool settle = true}) async {
  SharedPreferences.setMockInitialValues({});
  appLanguage.value = 'ar';
  tester.view.physicalSize = const Size(360, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: InkRipple.splashFactory),
      home: ZakatCalculatorPage(catalog: zakatTestCatalog(), market: market)));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> fill(WidgetTester tester, String key, String value) async {
  await tester.scrollUntilVisible(field(key), 250,
      scrollable: find.byType(Scrollable).first);
  final decoration = tester.widget<TextField>(field(key)).decoration!;
  expect(decoration.filled, isFalse);
  expect(decoration.fillColor, Colors.transparent);
  await tester.enterText(field(key), value);
  await tester.pump();
}

double value(WidgetTester t, String key) =>
    zakatNumber(t.widget<TextField>(field(key)).controller!.text);
Future<void> currency(WidgetTester t, String code) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
  await t.pumpAndSettle();
  await t.tap(field('currency'));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('zakat_choice_search')), code);
  await t.pump();
  await t.tap(
      find.text('$code — ${zakatTestCatalog().currency(code).label(false)}'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('SAR gold spot label uses grams, not an ambiguous abbreviation',
      (t) async {
    await show(t, ZakatMarketService(fetchJson: (u) async => zakatTestJson(u)));
    await currency(t, 'SAR');
    await t.scrollUntilVisible(field('gold_price'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(t.widget<TextField>(field('gold_price')).decoration!.suffixText,
        'SAR/جرام');
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'gold and silver values recalculate immediately after manual price edits',
      (t) async {
    await show(t, ZakatMarketService(fetchJson: (u) async => zakatTestJson(u)));
    await fill(t, 'gold_grams', '١٠');
    await fill(t, 'gold_price', '100');
    expect(value(t, 'gold_price'), 100);
    expect(find.text('1000.00 EGP'), findsOneWidget);
    await fill(t, 'silver_grams', '20');
    await fill(t, 'silver_price', '5');
    expect(find.text('100.00 EGP'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'changing currency converts written amounts rather than relabeling',
      (t) async {
    await show(t, ZakatMarketService(fetchJson: (u) async => zakatTestJson(u)));
    await fill(t, 'cash', '5000');
    await currency(t, 'USD');
    await t.scrollUntilVisible(field('cash'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(value(t, 'cash'), 100);
    await t.scrollUntilVisible(field('gold_price'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(value(t, 'gold_price'), closeTo(87.5, .000001));
    expect(t.takeException(), isNull);
  });
  testWidgets('slow automatic refresh preserves a price the user just typed',
      (t) async {
    final gate = Completer<void>();
    await show(t, ZakatMarketService(fetchJson: (u) async {
      await gate.future;
      return zakatTestJson(u);
    }), settle: false);
    await fill(t, 'gold_price', '123');
    gate.complete();
    await t.pumpAndSettle();
    expect(value(t, 'gold_price'), 123);
    expect(find.text('سعر معدل يدويًا'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('currency conversion also preserves a manual metal valuation',
      (t) async {
    await show(t, ZakatMarketService(fetchJson: (u) async => zakatTestJson(u)));
    await fill(t, 'gold_grams', '10');
    await fill(t, 'gold_price', '100');
    await currency(t, 'USD');
    await t.scrollUntilVisible(field('gold_price'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(value(t, 'gold_price'), 2);
    expect(value(t, 'gold_grams'), 10);
    expect(find.text('20.00 USD'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('choosing a country during refresh fills prices in its currency',
      (t) async {
    final gate = Completer<void>();
    await show(t, ZakatMarketService(fetchJson: (u) async {
      await gate.future;
      return zakatTestJson(u);
    }), settle: false);
    await t.tap(field('country'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await t.enterText(
        find.byKey(const ValueKey('zakat_choice_search')), 'United States');
    await t.pump();
    await t.tap(find.text(zakatTestCatalog().country('US').ar));
    await t.pump(const Duration(milliseconds: 300));
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('USD — دولار أمريكي'), findsOneWidget);
    await t.scrollUntilVisible(field('gold_price'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(value(t, 'gold_price'), closeTo(87.5, .000001));
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'offline currency change keeps existing money when conversion is unavailable',
      (t) async {
    await show(
        t,
        ZakatMarketService(
            fetchJson: (_) async => throw const SocketException('offline')));
    await fill(t, 'cash', '5000');
    await currency(t, 'USD');
    expect(find.text('EGP — جنيه مصري'), findsOneWidget);
    await t.scrollUntilVisible(field('cash'), 250,
        scrollable: find.byType(Scrollable).first);
    expect(value(t, 'cash'), 5000);
    expect(t.takeException(), isNull);
  });
}
