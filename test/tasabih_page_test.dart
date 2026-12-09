import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qoout/app_localizations.dart';
import 'package:qoout/data/tasabih.dart';
import 'package:qoout/pages/tasabih_page.dart';
import 'package:qoout/tasbih_counter_store.dart';

void main() {
  testWidgets('session and lifetime resets are independent and a new session starts at zero', (tester) async {
    SharedPreferences.setMockInitialValues({});
    appLanguage.value = 'ar';
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Tajawal'),
      home: Directionality(textDirection: TextDirection.rtl,
        child: TasbihSessionPage(entry: propheticTasabih.first)),
    ));
    await tester.pumpAndSettle();

    Future<void> tapCounter() async {
      await tester.ensureVisible(find.byKey(const ValueKey('tasbih_increment')));
      await tester.tap(find.byKey(const ValueKey('tasbih_increment')));
      await tester.pumpAndSettle();
    }
    await tapCounter();
    await tapCounter();
    final ring = tester.getRect(find.byKey(const ValueKey('tasbih_increment')));
    final reset = tester.getRect(find.byKey(const ValueKey('tasbih_reset_session')));
    expect(ring.center.dx, closeTo(195, 1));
    expect(reset.top, greaterThan(ring.bottom));
    expect(reset.center.dx, greaterThan(ring.center.dx));
    final phrase = find.text(propheticTasabih.first.text);
    expect(tester.widget<Text>(phrase).style?.fontFamily, isNull);
    expect(DefaultTextStyle.of(tester.element(phrase)).style.fontFamily, 'Tajawal');
    expect(TasbihCounterStore.instance.totalFor(propheticTasabih.first.id), BigInt.from(2));
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_session_count'))).data, '2');

    await tester.tap(find.byKey(const ValueKey('tasbih_reset_session')));
    await tester.pump();
    expect(TasbihCounterStore.instance.total, BigInt.from(2));
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_session_count'))).data, '0');
    await tapCounter();
    await TasbihCounterStore.instance.increment(propheticTasabih.last.id);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_total_count'))).data, '3');

    await tester.ensureVisible(find.byKey(const ValueKey('tasbih_reset_total')));
    await tester.tap(find.byKey(const ValueKey('tasbih_reset_total')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تصفير'));
    await tester.pumpAndSettle();
    expect(TasbihCounterStore.instance.totalFor(propheticTasabih.first.id), BigInt.zero);
    expect(TasbihCounterStore.instance.totalFor(propheticTasabih.last.id), BigInt.one);
    expect(TasbihCounterStore.instance.total, BigInt.one);
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_session_count'))).data, '1');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: TasbihSessionPage(entry: propheticTasabih.last)));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_session_count'))).data, '0');
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_total_count'))).data, '1');
    await tester.pumpWidget(const MaterialApp(home: TasabihPage()));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('tasbih_total_count'))).data, '1');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
