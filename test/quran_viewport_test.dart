import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/quran/page_viewport.dart';

void main() {
  testWidgets('rotation keeps page 15 after starting at page 10', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = PageController(initialPage: 9, keepPage: false);
    final page = ValueNotifier(10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: page,
            builder: (context, n, _) => QuranPageViewport(
              page: n,
              child: PageView.builder(
                controller: controller,
                itemCount: 604,
                onPageChanged: (i) => page.value = i + 1,
                itemBuilder: (_, i) => Text('Page ${i + 1}'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    controller.jumpToPage(14);
    await tester.pumpAndSettle();
    expect(page.value, 15);
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(page.value, 15);
    expect(controller.page, 14);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    page.dispose();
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
