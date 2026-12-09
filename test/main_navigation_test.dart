import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qcf_quran/qcf_quran.dart';

import 'package:qoout/main.dart';
import 'package:qoout/pages/quran_home_page.dart';
import 'package:qoout/quran/reader_drawer.dart';

void main() {
  testWidgets('starts on the middle Home destination with Quran at the physical right', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final platformCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ar'),
      supportedLocales: [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Directionality(textDirection: TextDirection.rtl, child: MainShell()),
    ));
    await tester.pumpAndSettle();
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 2);
    expect(bar.destinations.whereType<NavigationDestination>().map((item) => item.label),
        ['القرآن', 'الأذكار', 'الرئيسية', 'الصلاة', 'المزيد']);
    Finder label(String value) => find.descendant(of: find.byType(NavigationBar), matching: find.text(value));
    expect(tester.getCenter(label('القرآن')).dx, greaterThan(tester.getCenter(label('المزيد')).dx));
    await tester.tap(label('الأذكار'));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(find.text('تسابيح'), findsOneWidget);

    // Open Quran from Dhikr so returning to Home is not an accidental result
    // of the underlying tab already being Home.
    await tester.tap(label('القرآن'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderPage), findsOneWidget);
    final quran = tester.widget<PageviewQuran>(find.byType(PageviewQuran));
    expect(quran.theme?.verseTextColor, Colors.black);
    expect(quran.theme?.pageBackgroundColor, const Color(0xFFFFF9F1));
    expect(quran.theme?.verseNumberColor, const Color(0xFF533B2B));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderPage), findsOneWidget);
    expect(platformCalls.any((call) => call.method == 'SystemChrome.setEnabledSystemUIMode' &&
        call.arguments == 'SystemUiMode.edgeToEdge'), isTrue);

    await tester.tap(find.byIcon(Icons.menu_open_rounded));
    await tester.pumpAndSettle();
    final drawerNavigation = find.byKey(const ValueKey('quran_drawer_navigation'));
    expect(find.byType(QuranReaderDrawer), findsOneWidget);
    expect(tester.takeException(), isNull);
    final indexSwitcher = find.byType(SegmentedButton<bool>);
    expect(indexSwitcher, findsOneWidget);
    await tester.tap(find.descendant(of: indexSwitcher, matching: find.text('الأجزاء')));
    await tester.pumpAndSettle();
    expect(tester.widget<SegmentedButton<bool>>(indexSwitcher).selected, {true});
    expect(tester.takeException(), isNull);
    await tester.tap(find.descendant(of: indexSwitcher, matching: find.text('السور')));
    await tester.pumpAndSettle();
    expect(tester.widget<SegmentedButton<bool>>(indexSwitcher).selected, {false});
    expect(tester.takeException(), isNull);
    final drawerBar = tester.widget<BottomNavigationBar>(drawerNavigation);
    expect(drawerBar.items.map((item) => item.label), ['الفهرس', 'الختمة', 'الفواصل', 'المفضلة']);
    await tester.tap(find.descendant(of: drawerNavigation, matching: find.text('الفواصل')));
    await tester.pumpAndSettle();
    for (final color in ['red', 'yellow', 'green', 'blue']) {
      expect(find.descendant(of: find.byKey(ValueKey('quran_bookmark_$color')),
        matching: find.byIcon(Icons.bookmark_border_rounded)), findsOneWidget);
    }
    await tester.tap(find.descendant(of: drawerNavigation, matching: find.text('الختمة')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('khatma_start_new')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('khatma_days')), findsOneWidget);
    expect(find.byType(QuranReaderPage), findsOneWidget); // No separate khatma route.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
    // Dispose Home's timer/listeners at the end of the test.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
