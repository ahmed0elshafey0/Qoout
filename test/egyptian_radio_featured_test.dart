import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/radio/radio_catalog.dart';
import 'package:qoout/radio/radio_page.dart';

void main() {
  test('Cairo stream is independent of MP3Quran and uses HTTPS', () {
    expect(egyptianQuranRadioStation.name, 'إذاعة القرآن الكريم من القاهرة');
    expect(Uri.parse(egyptianQuranRadioStation.url).scheme, 'https');
    expect(egyptianQuranRadioStation.url,
        'https://radio.xecod.com/station/quran-cairo');
    expect(egyptianQuranRadioStation.id, isNegative);
  });

  testWidgets('Cairo feature appears above all categories without playing',
      (tester) async {
    final catalog = Future.value(<IslamicRadioStation>[
      const IslamicRadioStation(11, 'قارئ', 'https://example.org/test'),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: IslamicRadioPage(stationsFuture: catalog),
    ));
    await tester.pumpAndSettle();
    final featured = find.byKey(const ValueKey('egyptian-quran-radio-featured'));
    expect(featured, findsOneWidget);
    expect(find.text('الراديو اللايف'), findsOneWidget);
    expect(tester.getTopLeft(featured).dy,
        lessThan(tester.getTopLeft(find.text('الراديو اللايف')).dy));
    await tester.tap(featured);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('radio-play')), findsOneWidget);
    expect(find.text('إذاعة القاهرة • بث عبر Xecod'), findsOneWidget);
  });

  testWidgets('Cairo station remains accessible if MP3Quran fails',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: IslamicRadioPage(
        stationsFuture: Future<List<IslamicRadioStation>>.error(
          const FormatException('offline API'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('egyptian-quran-radio-featured')),
        findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });
}
