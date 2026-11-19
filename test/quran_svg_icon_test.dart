import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/qoout_svg_icons.dart';

void main() {
  testWidgets('New Quran icon loads in navigation and home sizes',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              QooutAyahIcon(color: Color(0xFF166A46), size: 24),
              QooutAyahIcon(color: Color(0xFF00B8B8), size: 27),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byType(QooutAyahIcon), findsNWidgets(2));
    final icons = tester.widgetList<QooutAyahIcon>(find.byType(QooutAyahIcon)).toList();
    expect(icons.map((icon) => icon.size), <double>[24, 27]);
    expect(tester.takeException(), isNull);
  });
}
