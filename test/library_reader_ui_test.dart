import 'package:flutter/services.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qoout/library/islamic_library.dart';
import 'package:qoout/library/library_style.dart';
import 'package:qoout/library/book_database.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

Future<void> workerSettle(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 120)),
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Map<String, dynamic> book;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('qoout_reader_ui');
    PathProviderPlatform.instance = _Paths(dir.path);
    SharedPreferences.setMockInitialValues({});
    book = {
      'path': 'sample/book',
      'title_ar': 'كتاب الآداب والقراءة',
      'main_author_name_ar': 'مؤلف الكتاب',
      'page_count': 2,
    };
    final key = IslamicBookStore.instance.key(book['path']);
    final db = await openDatabase(
      (await IslamicBookStore.instance.file('$key.db')).path,
    );
    await db.execute(
      'CREATE TABLE pages(n INTEGER PRIMARY KEY, part TEXT, page TEXT, body TEXT)',
    );
    await db.execute('CREATE TABLE toc(title TEXT, n INTEGER)');
    await db.execute('CREATE VIRTUAL TABLE search USING fts5(text)');
    final b = db.batch();
    b.insert('pages', {
      'n': 1,
      'part': '1',
      'page': '10',
      'body': 'العلم نور والكتاب خير جليس.',
    });
    b.insert('pages', {
      'n': 2,
      'part': '1',
      'page': '11',
      'body': 'أدب القراءة وطلب العلم.',
    });
    b.insert('toc', {'title': 'الباب الأول', 'n': 1});
    b.rawInsert('INSERT INTO search(rowid,text) VALUES(?,?)', [
      1,
      normalizeBookSearch('العلم نور والكتاب خير جليس'),
    ]);
    await b.commit();
    await db.close();
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  Future<void> pumpReader(WidgetTester t, {bool dark = false}) async {
    SharedPreferences.setMockInitialValues({'book_dark': dark});
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: IslamicBookReader(book: book),
        ),
      ),
    );
    for (var i = 0;
        i < 60 && find.text('العلم نور والكتاب خير جليس.').evaluate().isEmpty;
        i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    await workerSettle(t);
  }

  for (final dark in [false, true]) {
    testWidgets(
      'reader panels match appearance and preserve font controls dark=$dark',
      (t) async {
        t.view.physicalSize = const Size(360, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await pumpReader(t, dark: dark);
        expect(find.text('العلم نور والكتاب خير جليس.'), findsOneWidget);
        final back = find.byTooltip('إعدادات القراءة');
        expect(Theme.of(t.element(back)).iconTheme.color, bookAccent(dark));
        await t.tap(back);
        await workerSettle(t);
        expect(
          find.byKey(const ValueKey('book_font_size_slider')),
          findsOneWidget,
        );
        expect(
          Theme.of(t.element(find.byKey(const ValueKey('book_font_increase'))))
              .colorScheme
              .primary,
          bookAccent(dark),
        );
        await t.tap(find.byKey(const ValueKey('book_font_increase')));
        await workerSettle(t);
        expect(
          (await SharedPreferences.getInstance()).getDouble('book_text_size'),
          24,
        );
        final selector = t.widget<DropdownButtonFormField<String>>(
          find.byKey(const ValueKey('book_font_selector')),
        );
        expect(selector.initialValue, 'KFGQPC Uthman Taha Naskh');
        await t.tap(find.byKey(const ValueKey('book_font_selector')));
        await workerSettle(t);
        final dropdown = t.widget<DropdownButton<String>>(
          find
              .descendant(
                of: find.byKey(const ValueKey('book_font_selector')),
                matching: find.byType(DropdownButton<String>),
              )
              .first,
        );
        expect(dropdown.items!.length, 13);
        expect(t.takeException(), isNull);
        await t.tap(find.text('روبوتو').hitTestable().last);
        await workerSettle(t);
        expect(
          (await SharedPreferences.getInstance()).getString('book_font'),
          'Roboto',
        );
        await t.tap(find.byTooltip('إغلاق'));
        await workerSettle(t);
        await t.tap(find.text('الفهرس'));
        await workerSettle(t);
        expect(find.text('الباب الأول'), findsOneWidget);
        expect(
          Theme.of(t.element(find.byTooltip('إغلاق'))).scaffoldBackgroundColor,
          bookReaderTheme(ThemeData(), dark).scaffoldBackgroundColor,
        );
        await t.tap(find.byTooltip('إغلاق'));
        await workerSettle(t);
        await t.tap(find.byTooltip('إضافة فاصل'));
        await workerSettle(t);
        await t.tap(find.text('الفواصل'));
        await workerSettle(t);
        expect(find.text('فاصل القراءة'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('إغلاق'));
        await workerSettle(t);
        await t.tap(find.text('بحث'));
        await workerSettle(t);
        await t.enterText(
          find.byKey(const ValueKey('book_content_search')),
          'العلم',
        );
        await t.testTextInput.receiveAction(TextInputAction.search);
        await workerSettle(t);
        expect(find.text('صفحة 1'), findsOneWidget);
        expect(
          Theme.of(t.element(find.byKey(const ValueKey('book_content_search'))))
              .colorScheme
              .primary,
          bookAccent(dark),
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)),
        );
      },
    );
  }
  testWidgets(
    'text taps toggle immersive reading and reversed arrows keep their actions',
    (t) async {
      final calls = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpReader(t);
      await t.tap(find.text('العلم نور والكتاب خير جليس.'));
      await workerSettle(t);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('الفهرس'), findsNothing);
      expect(find.text('مؤلف الكتاب'), findsNothing);
      expect(
        calls.any(
          (c) =>
              c.method == 'SystemChrome.setEnabledSystemUIMode' &&
              c.arguments == 'SystemUiMode.immersiveSticky',
        ),
        true,
      );
      await t.tap(find.text('العلم نور والكتاب خير جليس.'));
      await workerSettle(t);
      expect(find.byType(AppBar), findsOneWidget);
      expect(
        (t
                .widget<IconButton>(find.byWidgetPredicate(
                    (w) => w is IconButton && w.tooltip == 'الصفحة التالية'))
                .icon as Icon)
            .icon,
        Icons.chevron_right_rounded,
      );
      await t.tap(find.byTooltip('الصفحة التالية'));
      await workerSettle(t);
      expect(find.text('صفحة 2 من 2'), findsOneWidget);
      expect(
        (t
                .widget<IconButton>(find.byWidgetPredicate(
                    (w) => w is IconButton && w.tooltip == 'الصفحة السابقة'))
                .icon as Icon)
            .icon,
        Icons.chevron_left_rounded,
      );
      await t.pumpWidget(const SizedBox());
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
    },
  );
  testWidgets('book card wraps long titles on narrow screens', (t) async {
    t.view.physicalSize = const Size(320, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: Scaffold(
            body: LibraryBookCard(
              title:
                  'عنوان طويل لكتاب من كتب المكتبة الإسلامية المتاحة للقراءة',
              author: 'اسم المؤلف طويل أيضًا',
              details: '14500 صفحة • استكمال من صفحة 120',
              trailing: IconButton(
                onPressed: () {},
                icon: const Icon(Icons.more_horiz),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
  });
  test(
    'reader offers every font family declared in application assets',
    () async {
      final yaml = await File('pubspec.yaml').readAsString();
      final families = RegExp(r'family: (.+)')
          .allMatches(yaml)
          .map((m) => m.group(1)!.trim())
          .toSet();
      expect(bookFonts.keys.toSet(), families);
    },
  );
}
