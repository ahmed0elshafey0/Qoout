import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/library/book_database.dart';
import 'package:qoout/library/book_files.dart';
import 'package:qoout/library/book_cache.dart';

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('qoout_reliability');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  test(
    'corrupt cache refetches once, deduplicates and retains good data offline',
    () async {
      final cache = BookCatalogCache(root);
      const path = 'books/a/book_metadata.json';
      await cache.file(path).writeAsString('{broken');
      var requests = 0;
      final gate = Completer<void>(), started = Completer<void>();
      Future<dynamic> fetch() async {
        requests++;
        started.complete();
        await gate.future;
        return {
          'title_ar': 'كتاب',
          'main_author_name_ar': 'المؤلف',
          '_catalog_path': 'books/a',
        };
      }

      final a = cache.get(path, fetch), b = cache.get(path, fetch);
      await started.future;
      gate.complete();
      expect((await a)['title_ar'], 'كتاب');
      await b;
      expect(requests, 1);
      await cache.get(path, () async => throw StateError('offline'));
      expect((await cache.catalog()).single['main_author_name_ar'], 'المؤلف');
      final text = await cache.file(path).readAsString();
      expect(jsonDecode(text)['cache_schema'], 1);
      expect(
        (await cache.get(
          path,
          () async => throw StateError('offline'),
          refresh: true,
        ))['title_ar'],
        'كتاب',
      );
      expect(await cache.file(path).readAsString(), text);
    },
  );
  test(
    'dirty local catalog rebuilds from legacy and new cache records',
    () async {
      final c = BookCatalogCache(root);
      await c.file('a/book_metadata.json').writeAsString(
            jsonEncode({'title_ar': 'قديم', '_catalog_path': 'a'}),
          );
      expect((await c.catalog()).length, 1);
      await c.get(
        'b/book_metadata.json',
        () async => {'title_ar': 'جديد', '_catalog_path': 'b'},
      );
      final restored = BookCatalogCache(root);
      expect((await restored.catalog()).length, 2);
      expect(await File('${root.path}/catalog_index_dirty').exists(), false);
    },
  );
  for (final phase in [0, 1, 2, 3, 4]) {
    test(
      'recovery restores old book pair at interruption phase $phase',
      () async {
        File f(String ext) => File('${root.path}/book$ext');
        await f('.db').writeAsString('old database');
        await f('.installed.json').writeAsString('old metadata');
        await f('.partial.db').writeAsString('new database');
        await f('.next.json').writeAsString('new metadata');
        await atomicBookJson(f('.installing.json'), {
          'database': true,
          'record': true,
        });
        if (phase >= 1) await f('.db').rename(f('.previous.db').path);
        if (phase >= 2) {
          await f('.installed.json').rename(f('.previous.json').path);
        }
        if (phase >= 3) await f('.partial.db').rename(f('.db').path);
        if (phase >= 4) await f('.next.json').rename(f('.installed.json').path);
        await BookInstallTransactions(root).recoverAll();
        expect(await f('.db').readAsString(), 'old database');
        expect(await f('.installed.json').readAsString(), 'old metadata');
        expect(await f('.installing.json').exists(), false);
      },
    );
  }
  test(
    'incomplete first install is removed and committed book survives restart',
    () async {
      File f(String ext) => File('${root.path}/fresh$ext');
      await f('.db').writeAsString('incomplete');
      await f('.installed.json').writeAsString('incomplete');
      await atomicBookJson(f('.installing.json'), {
        'database': false,
        'record': false,
      });
      final tx = BookInstallTransactions(root);
      await tx.recoverAll();
      expect(await f('.db').exists(), false);
      final staged = await f('.partial.db').writeAsString('complete');
      await tx.commit('fresh', staged, {'title_ar': 'جاهز'});
      await BookInstallTransactions(root).recoverAll();
      expect(await f('.db').readAsString(), 'complete');
      expect(
        jsonDecode(await f('.installed.json').readAsString())['title_ar'],
        'جاهز',
      );
    },
  );
  test(
      'JSONL import keeps UI event loop free and migrates old source IDs to an index',
      () async {
    final path = '${root.path}/large.db';
    var db = await openDatabase(path);
    await db.execute(
      'CREATE TABLE pages(n INTEGER PRIMARY KEY,source_id INTEGER,part TEXT,page TEXT,body TEXT)',
    );
    await db.execute('CREATE TABLE toc(title TEXT,n INTEGER)');
    await db.execute('CREATE VIRTUAL TABLE search USING fts5(text)');
    final input = File('${root.path}/p.jsonl');
    await input.writeAsString(
      List.generate(
        3500,
        (i) => jsonEncode({
          'sequence_num': i + 1,
          'page_id': 10000 + i,
          'body': 'العلم نور. ' * 60,
        }),
      ).join('\n'),
    );
    var ticks = 0;
    final timer = Timer.periodic(
      const Duration(milliseconds: 1),
      (_) => ticks++,
    );
    try {
      await db.importJsonl(
        input.path,
        'pages.jsonl',
        3500,
        '${root.path}/cancel',
      );
    } finally {
      timer.cancel();
    }
    expect(ticks, greaterThan(0));
    expect(
      Sqflite.firstIntValue(await db.rawQuery('SELECT count(*) FROM pages')),
      3500,
    );
    final toc = await File('${root.path}/toc.jsonl').writeAsString(
        jsonEncode({'page_id': 10001, 'title_text': 'باب العلم'}));
    await db.importJsonl(toc.path, 'toc.jsonl', 1, '${root.path}/cancel');
    expect((await db.query('toc')).single['n'], 2);
    await db.execute('DROP INDEX pages_source_id_idx');
    await db.close();
    db = await openDatabase(path, readOnly: true);
    expect(
      (await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT n FROM pages WHERE source_id=?',
        [10001],
      ))
          .single['detail']
          .toString(),
      contains('pages_source_id_idx'),
    );
    await db.close();
  });
  test('cancellation rolls back the in-flight import transaction', () async {
    final db = await openDatabase('${root.path}/cancel.db');
    await db.execute(
      'CREATE TABLE pages(n INTEGER PRIMARY KEY,source_id INTEGER,part TEXT,page TEXT,body TEXT)',
    );
    await db.execute('CREATE VIRTUAL TABLE search USING fts5(text)');
    final p = await File('${root.path}/p.jsonl').writeAsString(
      jsonEncode({'sequence_num': 1, 'page_id': 1, 'body': 'نص'}),
    );
    final cancel = await File('${root.path}/cancel').writeAsString('cancel');
    try {
      await expectLater(
        db.importJsonl(p.path, 'pages.jsonl', 1, cancel.path),
        throwsStateError,
      );
    } finally {
      await db.close();
    }
  });
}
