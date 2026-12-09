import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:qoout/tafsir/tafsir_catalog.dart';
import 'package:qoout/tafsir/tafsir_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Uint8List chapter(int surah) => Uint8List.fromList(utf8.encode(jsonEncode([
    for (var ayah = 1; ayah <= quranVerseCounts[surah - 1]; ayah++)
      {'surah': surah, 'ayah': ayah,
        'text': surah == 2 && ayah <= 5 ? 'شرح مشترك' : 'شرح $surah:$ayah'},
  ])));
  TafsirChapter spec(int surah, Uint8List bytes) => TafsirChapter(surah, bytes.length,
    sha1.convert([...utf8.encode('blob ${bytes.length}\u0000'), ...bytes]).toString());

  test('combined progress stays continuous when a parallel chapter is committed', () {
    const edition = TafsirEdition(id: 'progress', slug: 'progress', title: '', author: '',
      description: '', source: '', bytes: 100);
    final job = TafsirTransfer(edition);
    job.received(1, 30, 30); job.received(2, 20, 20);
    expect(job.progress, .5);
    job.completed(const TafsirChapter(1, 30, 'hash'));
    expect(job.progress, .5); expect(job.currentBytes, 20);
    job.received(3, 10, 10);
    expect(job.progress, .6);
    job.completed(const TafsirChapter(2, 20, 'hash'));
    expect(job.progress, .6); expect(job.chapters, 2);
  });

  test('verse navigation crosses surahs and stops at Quran boundaries', () {
    expect(tafsirVersePosition(tafsirVerseId(1, 7) + 1), (2, 1));
    expect(tafsirVersePosition(6236), (114, 6));
    expect(() => tafsirVersePosition(0), throwsRangeError);
    expect(() => tafsirVerseId(2, 287), throwsRangeError);
  });

  test('chapter integrity rejects tampered bytes and duplicate ayahs', () {
    final bytes = chapter(1), original = spec(1, chapter(1));
    final payload = <String, Object>{'data': bytes, 'surah': 1, 'bytes': original.bytes, 'sha': original.sha};
    expect(parseTafsirChapter(payload), hasLength(7));
    final tampered = Uint8List.fromList(bytes)..[20] ^= 1;
    expect(() => parseTafsirChapter({...payload, 'data': tampered}), throwsA(isA<TafsirFailure>()));
    final list = jsonDecode(utf8.decode(bytes)) as List;
    list[1]['ayah'] = 1;
    final invalid = Uint8List.fromList(utf8.encode(jsonEncode(list))), invalidSpec = spec(1, Uint8List.fromList(utf8.encode(jsonEncode(list))));
    expect(() => parseTafsirChapter({'data': invalid, 'surah': 1,
      'bytes': invalidSpec.bytes, 'sha': invalidSpec.sha}), throwsA(isA<TafsirFailure>()));
  });

  test('stop/resume, offline reopening, verse groups, hidden/order state and deletion', () async {
    SharedPreferences.setMockInitialValues({});
    final root = await Directory.systemTemp.createTemp('qoout_tafsir_test_');
    addTearDown(() => root.delete(recursive: true));
    final bytes = {for (var s = 1; s <= 114; s++) s: chapter(s)};
    final specs = [for (var s = 1; s <= 114; s++) spec(s, bytes[s]!)];
    final edition = TafsirEdition(id: tafsirCatalog.first.id, slug: tafsirCatalog.first.slug,
      title: 'Test', author: 'Test', description: '', source: tafsirCatalog.first.source,
      bytes: specs.fold(0, (a, b) => a + b.bytes));
    late TafsirStore first;
    first = TafsirStore(directory: root, manifestLoader: (_) async => specs,
      chapterLoader: (_, spec) async => bytes[spec.surah]!);
    var paused = false;
    first.addListener(() {
      if (!paused && (first.transfer?.chapters ?? 0) >= 2) {
        paused = true; first.cancelDownload();
      }
    });
    await expectLater(first.download(edition), throwsA(isA<TafsirFailure>().having((e) => e.code, 'code', 'cancelled')));
    expect(first.isInstalled(edition.id), isFalse);
    expect(await File('${root.path}/${edition.id}-${edition.version}.sqlite').exists(), isFalse);
    await first.close(); first.dispose();
    final partial = await databaseFactoryFfi.openDatabase('${root.path}/${edition.id}-${edition.version}.partial.sqlite');
    final saved = {for (final row in await partial.query('chapters')) row['surah'] as int};
    await partial.close();
    expect(saved, hasLength(2));
    final fetched = <int>[];
    var active = 0, peak = 0;
    final resumed = TafsirStore(directory: root, manifestLoader: (_) async => specs,
      chapterLoader: (_, spec) async {
        fetched.add(spec.surah); active++; if (active > peak) peak = active;
        try { await Future<void>.delayed(const Duration(milliseconds: 3)); return bytes[spec.surah]!; }
        finally { active--; }
      });
    await resumed.download(edition);
    expect(fetched.toSet(), {for (var s = 1; s <= 114; s++) if (!saved.contains(s)) s});
    expect(fetched, hasLength(112));
    expect(peak, greaterThan(1)); expect(peak, lessThanOrEqualTo(TafsirStore.parallelDownloads));
    expect(active, 0);
    expect(resumed.isInstalled(edition.id), isTrue);
    final passage = (await resumed.passage(edition, 2, 3))!;
    expect(passage.text, 'شرح مشترك');
    expect(passage.first, tafsirVerseId(2, 1)); expect(passage.last, tafsirVerseId(2, 5));
    await resumed.setVisible(edition.id, false);
    await resumed.reorder(0, 4);
    await resumed.close(); resumed.dispose();
    // No loader supplied: reopening and reading must not need any network.
    final offline = TafsirStore(directory: root);
    await offline.load();
    expect(offline.isInstalled(edition.id), isTrue);
    expect(offline.isVisible(edition.id), isFalse);
    expect(offline.ordered.last.id, edition.id);
    expect((await offline.passage(edition, 114, 6))!.text, 'شرح 114:6');
    await offline.delete(edition);
    expect(offline.isInstalled(edition.id), isFalse);
    expect(await File('${root.path}/${edition.id}-${edition.version}.sqlite').exists(), isFalse);
    await offline.close(); offline.dispose();
  });

  test('parallel failure drains workers and a retry completes the partial book', () async {
    SharedPreferences.setMockInitialValues({});
    final root = await Directory.systemTemp.createTemp('qoout_tafsir_failure_');
    addTearDown(() => root.delete(recursive: true));
    final bytes = {for (var s = 1; s <= 114; s++) s: chapter(s)};
    final specs = [for (var s = 1; s <= 114; s++) spec(s, bytes[s]!)];
    final edition = TafsirEdition(id: tafsirCatalog.first.id, slug: tafsirCatalog.first.slug,
      title: 'Test', author: 'Test', description: '', source: tafsirCatalog.first.source,
      bytes: specs.fold(0, (a, b) => a + b.bytes));
    var fail = true, active = 0;
    final store = TafsirStore(directory: root, manifestLoader: (_) async => specs,
      chapterLoader: (_, spec) async {
        active++;
        try {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          if (fail && spec.surah == 3) throw const TafsirFailure('network');
          return bytes[spec.surah]!;
        } finally { active--; }
      });
    await expectLater(store.download(edition), throwsA(isA<TafsirFailure>().having((e) => e.code, 'code', 'network')));
    expect(active, 0); expect(store.transfer, isNull);
    expect(store.isInstalled(edition.id), isFalse); expect(store.hasPartial(edition.id), isTrue);
    fail = false;
    await store.download(edition);
    expect(store.isInstalled(edition.id), isTrue); expect(active, 0);
    await store.close(); store.dispose();
  });

}
