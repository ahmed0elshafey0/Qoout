import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/main.dart';
import 'package:qoout/app_localizations.dart';

void main() {
  testWidgets('shared window and morning/evening controls each share a row',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'notify_morning_enabled': true, 'notify_evening_enabled': true});
    appLanguage.value = 'ar';
    tester.view.physicalSize = const Size(360, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const channel = MethodChannel('com.qoout/background');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => <String, dynamic>{});
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: const NotificationSettingsPage()));
    await tester.pumpAndSettle();
    final start = find.byKey(const ValueKey('notification_window_start'));
    final end = find.byKey(const ValueKey('notification_window_end'));
    await tester.scrollUntilVisible(start, 250);
    expect((tester.getCenter(start).dy - tester.getCenter(end).dy).abs(),
        lessThan(1));
    for (final group in ['morning', 'evening']) {
      final time = find.byKey(ValueKey('reminder_${group}_time'));
      final repeat = find.byKey(ValueKey('reminder_${group}_repeat'));
      await tester.scrollUntilVisible(time, 250);
      expect((tester.getCenter(time).dy - tester.getCenter(repeat).dy).abs(),
          lessThan(20));
      final row = find.ancestor(of: time, matching: find.byType(Row)).first;
      expect(find.descendant(of: row, matching: find.text('تكرار التنبيه كل')),
          findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
}
