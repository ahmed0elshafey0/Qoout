import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:qcf_quran/src/qcf_page.dart' show QooutQuranPageMetrics;
import 'package:qoout/quran/page_viewport.dart';

void main() {
  testWidgets('index jump stays on page 604 when rotating both ways', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = PageController(initialPage: 299, keepPage: false);
    final page = ValueNotifier(300);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: page,
            child: PageView.builder(
              controller: controller,
              itemCount: 604,
              onPageChanged: (i) => page.value = i + 1,
              itemBuilder: (_, i) => Text('Page ${i + 1}'),
            ),
            builder: (context, n, pager) {
              final landscape =
                  MediaQuery.orientationOf(context) == Orientation.landscape;
              return QuranPageViewport(
                page: n,
                header: landscape ? const Text('Header') : null,
                footer: landscape ? Text('Page number: $n') : null,
                child: pager!,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Page 300'), findsOneWidget);

    controller.jumpToPage(603);
    await tester.pumpAndSettle();
    expect(page.value, 604);
    expect(find.text('Page 604'), findsOneWidget);

    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(page.value, 604);
    expect(controller.page, 603);
    expect(find.text('Page 604'), findsOneWidget);
    expect(find.text('Page 300'), findsNothing);
    expect(find.text('Page number: 604'), findsOneWidget);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(controller.page, 603);
    expect(find.text('Page 604'), findsOneWidget);
    expect(find.text('Page 300'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    page.dispose();
  });
  testWidgets('landscape metadata scrolls above and below the page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const header = ValueKey('header');
    const footer = ValueKey('footer');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuranPageViewport(
            page: 318,
            header: const SizedBox(key: header, height: 32),
            footer: const SizedBox(key: footer, height: 40),
            child: Builder(
              builder: (context) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!context.mounted) return;
                  const QooutQuranPageMetrics(318, 800, 60, 800)
                      .dispatch(context);
                });
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    // 800 units of text plus 20 of clearance, at 2x viewport scale.
    expect(tester.getTopLeft(find.byKey(footer)).dy, closeTo(32 + 1640, .01));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(tester.getTopLeft(find.byKey(header)).dy, 0);
    expect(tester.getTopLeft(find.byKey(footer)).dy, greaterThan(400));

    scrollable.position.jumpTo(scrollable.position.maxScrollExtent / 2);
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(header)).dy, lessThan(0));
    expect(tester.getTopLeft(find.byKey(footer)).dy, greaterThan(400));

    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(footer)).dy, closeTo(400, .01));
  });

  testWidgets('small screens preserve reference width and fixed text scaling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late MediaQueryData data;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Tajawal'),
        home: Scaffold(
          body: QuranPageViewport(
            page: 1,
            child: Builder(
              builder: (c) {
                data = MediaQuery.of(c);
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    expect(data.size.width, 400);
    expect(data.textScaler.scale(20), 20);
    expect(data.size.height, 800);
  });
}
