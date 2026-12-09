import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/library/book_database.dart';
import 'package:qoout/library/islamic_library.dart';

void main() {
  test('Arabic catalog normalization preserves search across marks and hamzas',
      () {
    expect(normalizeBookSearch('إِبْرَاهِيم آداب'), 'ابراهيم اداب');
  });
  test(
      'Bundled FTS5 imports pages, searches Arabic and resolves contents offline',
      () async {
    final dir = await Directory.systemTemp.createTemp('qoout_book');
    final db = await openDatabase('${dir.path}/book.db');
    try {
      await db.execute(
          'CREATE TABLE pages(n INTEGER PRIMARY KEY, source_id INTEGER, body TEXT)');
      await db.execute('CREATE VIRTUAL TABLE search USING fts5(text)');
      final batch = db.batch();
      batch
          .insert('pages', {'n': 1, 'source_id': 123, 'body': 'آدابُ الطَّلب'});
      batch.rawInsert('INSERT INTO search(rowid,text) VALUES(?,?)',
          [1, normalizeBookSearch('آدابُ الطَّلب')]);
      await batch.commit();
      final found = await db.rawQuery(
          'SELECT rowid FROM search WHERE search MATCH ?', ['"اداب"']);
      expect(found.single['rowid'], 1);
      expect(
          (await db.query('pages', where: 'source_id=?', whereArgs: [123]))
              .single['n'],
          1);
    } finally {
      await db.close();
      await dir.delete(recursive: true);
    }
  });
}
