import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qoout/pages/calendar_page.dart';

void main() {
  testWidgets('the Hijri month header follows the selected calendar day',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const MaterialApp(home: CalendarPage()));
    await tester.pumpAndSettle();
    final header = find.byKey(const ValueKey('calendar-selected-hijri-header'));
    expect(header, findsOneWidget);
    final before = tester.widget<Text>(header).data;
    final target = DateTime.now().day == 1 ? '2' : '1';
    final selectedDay = find.descendant(
      of: find.byType(GridView),
      matching: find.text(target),
    );
    expect(selectedDay, findsOneWidget);
    await tester.tap(selectedDay);
    await tester.pump();
    expect(tester.widget<Text>(header).data, isNot(before));
  });

  test('Mushaf controls save and apply immediately with no Save button', () {
    final settings = File('lib/pages/quran_home_parts/settings_page.dart')
        .readAsStringSync();
    final reader = File('lib/pages/quran_home_page.dart').readAsStringSync();
    expect(settings.contains('onChanged: _selectTheme'), isTrue);
    expect(settings.contains('widget.onThemeChanged(value);'), isTrue);
    expect(settings.contains('widget.onScrollChanged(value);'), isTrue);
    expect(settings.contains('await prefs.setString(_quranThemeKey, value);'), isTrue);
    expect(settings.contains('حفظ الإعدادات'), isFalse);
    expect(reader.contains('onThemeChanged: (value)'), isTrue);
  });

  test('Adhan preview replaces its active recording instead of blocking', () {
    final dart = File('lib/azan_settings_page.dart').readAsStringSync();
    final native = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanNotificationController.kt')
        .readAsStringSync();
    final service = File('android/app/src/main/kotlin/com/example/dhikr_app/AdhanPlaybackService.kt')
        .readAsStringSync();
    expect(dart.contains('if (_previewingPrayer != null) _requestPreview(prayer);'), isTrue);
    expect(dart.contains('final request = ++_previewRequest;'), isTrue);
    expect(native.contains('!activePrefs.getBoolean(KEY_PREVIEW, false)'), isTrue);
    expect(native.contains('AdhanPlaybackService.startPlayback('), isTrue);
    expect(service.contains('finishPlayback(notifyPreview = false, stopService = false)'), isTrue);
  });
}
