import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'dart:convert';
import 'package:qoout/library/book_database.dart';

void main() { test('duplicate source sequence preserves all pages', checkDuplicateSequence); }

Future<void> checkDuplicateSequence() async {
  final dir = await Directory.systemTemp.createTemp('qoout103');
  final db = await Database.open('${dir.path}/book.db', false);
  try {
    await db.execute(
      'CREATE TABLE pages(n INTEGER PRIMARY KEY,source_id INTEGER,part TEXT,page TEXT,body TEXT)',
    );
    await db.execute('CREATE TABLE toc(title TEXT,n INTEGER)');
    await db.execute('CREATE VIRTUAL TABLE search USING fts5(text)');
    final pages = File('${dir.path}/pages.jsonl');
    await pages.writeAsString(
      [
        for (var i = 1; i <= 3; i++)
          jsonEncode({
            'sequence_num': 1,
            'page_id': i * 10,
            'part': i,
            'page_num': 179,
            'body': 'صفحة $i',
          }),
      ].join('\n'),
    );
    await db.importJsonl(pages.path, 'pages.jsonl', 3, '${dir.path}/cancel');
    final rows = await db.rawQuery('SELECT n,source_id FROM pages ORDER BY n');
    if (rows.length != 3 || rows[2]['n'] != 3 || rows[2]['source_id'] != 30) {
      throw StateError('Page loss/order');
    }
    final toc = File('${dir.path}/toc.jsonl');
    await toc.writeAsString(jsonEncode({'page_id': 30, 'title_text': 'باب'}));
    await db.importJsonl(toc.path, 'toc.jsonl', 1, '${dir.path}/cancel');
    if ((await db.rawQuery('SELECT n FROM toc')).single['n'] != 3) {
      throw StateError('TOC mismatch');
    }
    if ((await db.rawQuery('SELECT count(*) AS c FROM search')).single['c'] !=
        3) {
      throw StateError('Search rows lost');
    }
    print(
      'PASS: repeated sequence; pages preserved; TOC mapped; search indexed.',
    );
  } finally {
    await db.close();
    await dir.delete(recursive: true);
  }
}
