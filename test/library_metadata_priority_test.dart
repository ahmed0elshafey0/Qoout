import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/library/metadata_queue.dart';
import 'package:qoout/library/category_icons.dart';
import 'package:qoout/qoout_svg_icons.dart';
import 'package:qoout/library/library_style.dart';
import 'package:qoout/widgets/adhan_delivery_choice.dart';

void main() {
  test('search starts immediately while all background workers are blocked',
      () async {
    final started = <String>[];
    final done = <String, Completer<void>>{};
    final queue = MetadataLoadQueue((path) {
      started.add(path);
      return (done[path] = Completer<void>()).future;
    });
    queue.start(['a', 'b', 'c', 'd', 'e', 'wanted']);
    expect(started, ['a', 'b', 'c']);
    queue.prioritize((p) => p == 'wanted');
    expect(started, ['a', 'b', 'c', 'wanted']);
    queue.prioritize((p) => p == 'wanted');
    expect(started.where((p) => p == 'wanted').length, 1);
    done['wanted']!.complete();
    await Future<void>.delayed(Duration.zero);
    done['a']!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(started.contains('d'), true);
    queue.dispose();
    for (final c in done.values) {
      if (!c.isCompleted) c.complete();
    }
    await Future<void>.delayed(Duration.zero);
    expect(started.contains('e'), false);
  });
  test(
      'changing the query prioritizes new matches without losing remaining tasks',
      () async {
    final started = <String>[];
    final done = <String, Completer<void>>{};
    final queue = MetadataLoadQueue((path) {
      started.add(path);
      return (done[path] = Completer<void>()).future;
    });
    queue.start(['a', 'b', 'c', 'first', 'second', 'remaining']);
    queue.prioritize((p) => p == 'first');
    queue.prioritize((p) => p == 'second');
    done['first']!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(started.last, 'second');
    for (final name in ['a', 'b', 'c', 'second']) {
      done[name]!.complete();
    }
    await Future<void>.delayed(Duration.zero);
    expect(started.contains('remaining'), true);
    queue.dispose();
    done['remaining']!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(started.toSet().length, started.length);
  });
  test('failed metadata does not stop unrelated background books', () async {
    final started = <String>[];
    final q = MetadataLoadQueue((p) async {
      started.add(p);
      if (p == 'bad') throw StateError('network');
    }, backgroundWorkers: 1);
    q.start(['bad', 'good']);
    await Future<void>.delayed(Duration.zero);
    expect(started, ['bad', 'good']);
    q.dispose();
  });
  test('tafseer and its books use the Quran glyph', () {
    const path = '03__التفسير';
    expect(shamelaCategoryGlyph(path, color: Colors.green, size: 24),
        isA<QooutAyahIcon>());
    expect(shamelaBookCategoryGlyph(
      '$shamelaLibraryPath/$path/book.json', color: Colors.green, size: 24,
    ), isA<QooutAyahIcon>());
    for (final (path, icon) in [
      ('38__الطب', Icons.medical_services_outlined),
      ('28__البلدان-والرحلات', Icons.travel_explore_rounded),
      ('unknown', Icons.category_outlined),
    ]) {
      final glyph = shamelaCategoryGlyph(path, color: Colors.green, size: 24);
      expect(glyph, isA<Icon>().having((widget) => widget.icon, 'icon', icon));
    }
  });
  testWidgets('adhan mode is selected by radio tiles and survives rebuild',
      (t) async {
    String value = 'persistent';
    await t.pumpWidget(MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: StatefulBuilder(
            builder: (c, set) => Scaffold(
                body: AdhanDeliveryChoice(
                    value: value, onChanged: (v) => set(() => value = v))))));
    expect(find.byType(DropdownButton<String>), findsNothing);
    await t.tap(find.byKey(const ValueKey('adhan_delivery_notification')));
    await t.pumpAndSettle();
    expect(value, 'notification');
    expect(
        t
            .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
            .groupValue,
        'notification');
    await t.tap(find.byKey(const ValueKey('adhan_delivery_persistent')));
    await t.pumpAndSettle();
    expect(value, 'persistent');
    expect(t.takeException(), isNull);
  });
  testWidgets('installed book icon has no decorated cover', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: LibraryBookCard(title: 'كتاب محمّل', plainIcon: true))));
    final icon = find.byIcon(Icons.auto_stories_outlined);
    expect(icon, findsOneWidget);
    expect(
        find.ancestor(
            of: icon,
            matching: find.byWidgetPredicate(
                (w) => w is Container && w.decoration != null)),
        findsNothing);
  });
}
