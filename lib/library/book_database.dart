import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart' as sql;

import 'book_text.dart';

/// Owns a connection on a worker isolate. JSONL decoding, SQL and FTS5 never
/// execute on Flutter's UI isolate.
class Database {
  Database._();
  final _events = ReceivePort();
  final _pending = <int, Completer<dynamic>>{};
  final _ready = Completer<SendPort>();
  late SendPort _commands;
  Isolate? _worker;
  int _next = 0;
  bool _closed = false;
  Future<void>? _closing;
  static Future<Database> open(String path, bool readOnly) async {
    final db = Database._();
    db._events.listen((m) {
      if (m is SendPort) {
        if (!db._ready.isCompleted) db._ready.complete(m);
        return;
      }
      if (m is Map) {
        final c = db._pending.remove(m['id']);
        if (c == null) return;
        if (m['error'] != null) {
          c.completeError(StateError(m['error'] as String));
        } else {
          c.complete(m['value']);
        }
        return;
      }
      final e = StateError('Book worker exited: $m');
      if (!db._ready.isCompleted) db._ready.completeError(e);
      for (final c in db._pending.values) {
        c.completeError(e);
      }
      db._pending.clear();
    });
    try {
      db._worker = await Isolate.spawn(
        _bookDatabaseWorker,
        [db._events.sendPort, path, readOnly],
        onError: db._events.sendPort,
        onExit: db._events.sendPort,
      );
      db._commands = await db._ready.future;
      return db;
    } catch (_) {
      db._worker?.kill();
      db._events.close();
      rethrow;
    }
  }

  Future<dynamic> _call(String op, [Map<String, Object?> args = const {}]) {
    if (_closed) return Future.error(StateError('Database is closed'));
    final id = ++_next, c = Completer<dynamic>();
    _pending[id] = c;
    _commands.send({'id': id, 'op': op, ...args});
    return c.future;
  }

  Future<void> execute(String statement) async {
    await _call('execute', {'sql': statement});
  }

  Future<List<Map<String, Object?>>> rawQuery(
    String statement, [
    List<Object?> args = const [],
  ]) async => (await _call('query', {'sql': statement, 'args': args}) as List)
      .map((r) => Map<String, Object?>.from(r as Map))
      .toList();
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    int? limit,
  }) => rawQuery(
    'SELECT ${columns?.join(',') ?? '*'} FROM $table${where == null ? '' : ' WHERE $where'}${limit == null ? '' : ' LIMIT $limit'}',
    whereArgs ?? [],
  );
  Batch batch() => Batch(this);
  Future<void> importJsonl(
    String path,
    String kind,
    int rows,
    String cancellationFile,
  ) async {
    await _call('import', {
      'path': path,
      'kind': kind,
      'rows': rows,
      'cancel': cancellationFile,
    });
  }

  Future<void> close() => _closing ??= () async {
    if (_closed) return;
    try {
      await _call('close');
    } finally {
      _closed = true;
      _events.close();
      _worker?.kill();
    }
  }();
}

class Batch {
  Batch(this.db);
  final Database db;
  final List<List<Object?>> _pending = [];
  void insert(String table, Map<String, Object?> values) => rawInsert(
    'INSERT INTO $table (${values.keys.join(',')}) VALUES (${List.filled(values.length, '?').join(',')})',
    values.values.toList(),
  );
  void rawInsert(String statement, List<Object?> values) =>
      _pending.add([statement, values]);
  Future<void> commit({bool noResult = true}) async {
    final items = List<List<Object?>>.from(_pending);
    _pending.clear();
    await db._call('batch', {'commands': items});
  }
}

Future<Database> openDatabase(
  String path, {
  bool readOnly = false,
  int? version,
  Future<void> Function(Database, int)? onCreate,
}) async {
  final db = await Database.open(path, readOnly);
  try {
    if (onCreate != null) await onCreate(db, version ?? 1);
    return db;
  } catch (_) {
    await db.close();
    rethrow;
  }
}

class Sqflite {
  static int? firstIntValue(List<Map<String, Object?>> rows) =>
      rows.isEmpty ? null : rows.first.values.first as int?;
}

void _ensureIndex(sql.Database db) {
  if (db
          .select(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='pages'",
          )
          .isNotEmpty &&
      db
          .select('PRAGMA table_info(pages)')
          .any((r) => r['name'] == 'source_id')) {
    db.execute(
      'CREATE INDEX IF NOT EXISTS pages_source_id_idx ON pages(source_id)',
    );
  }
}

Future<void> _bookDatabaseWorker(List<Object> args) async {
  final reply = args[0] as SendPort,
      path = args[1] as String,
      readOnly = args[2] as bool;
  sql.Database? owned;
  final commands = ReceivePort();
  try {
    if (readOnly) {
      sql.Database? migration;
      try {
        migration = sql.sqlite3.open(path, mode: sql.OpenMode.readWrite);
        _ensureIndex(migration);
      } catch (_) {
        /* Still permit reads on a read-only filesystem. */
      } finally {
        migration?.close();
      }
    }
    final db = sql.sqlite3.open(
      path,
      mode: readOnly ? sql.OpenMode.readOnly : sql.OpenMode.readWriteCreate,
    );
    owned = db;
    if (!readOnly) _ensureIndex(db);
    reply.send(commands.sendPort);
    await for (final dynamic raw in commands) {
      final m = raw as Map, id = m['id'];
      try {
        dynamic result;
        switch (m['op']) {
          case 'execute':
            db.execute(m['sql'] as String);
            break;
          case 'query':
            result = db
                .select(
                  m['sql'] as String,
                  List<Object?>.from(m['args'] as List),
                )
                .map((r) => Map<String, Object?>.from(r))
                .toList();
            break;
          case 'batch':
            db.execute('BEGIN');
            try {
              for (final c in m['commands'] as List) {
                db.execute(c[0] as String, List<Object?>.from(c[1] as List));
              }
              db.execute('COMMIT');
            } catch (_) {
              db.execute('ROLLBACK');
              rethrow;
            }
            break;
          case 'import':
            await _import(db, m);
            break;
          case 'close':
            db.close();
            owned = null;
            reply.send({'id': id, 'value': null});
            return;
          default:
            throw StateError('Unknown operation');
        }
        reply.send({'id': id, 'value': result});
      } catch (e) {
        reply.send({'id': id, 'error': e.toString()});
      }
    }
  } finally {
    commands.close();
    owned?.close();
  }
}

Future<void> _import(sql.Database db, Map m) async {
  final pages = m['kind'] == 'pages.jsonl',
      cancel = File(m['cancel'] as String);
  if (!pages) _ensureIndex(db);
  final page = pages
      ? db.prepare(
          'INSERT INTO pages(n,source_id,part,page,body) VALUES(?,?,?,?,?)',
        )
      : null;
  final search = pages
      ? db.prepare('INSERT INTO search(rowid,text) VALUES(?,?)')
      : null;
  final lookup = !pages
      ? db.prepare('SELECT n FROM pages WHERE source_id=? LIMIT 1')
      : null;
  final toc = !pages
      ? db.prepare('INSERT INTO toc(title,n) VALUES(?,?)')
      : null;
  int count = 0;
  bool transaction = false;
  try {
    db.execute('BEGIN');
    transaction = true;
    await for (final line in File(
      m['path'] as String,
    ).openRead().transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.trim().isEmpty) continue;
      if (count % 100 == 0 && cancel.existsSync()) {
        throw const FileSystemException('تم إلغاء التحميل');
      }
      final row = jsonDecode(line) as Map;
      count++;
      if (pages) {
        // Source sequence numbers can restart in each volume. File order is canonical.
        final n = count;
        final body = '${row['body'] ?? ''}';
        page!.execute([
          n,
          row['page_id'],
          '${row['part'] ?? ''}',
          '${row['page_num'] ?? n}',
          body,
        ]);
        search!.execute([n, normalizeBookSearch(body)]);
      } else {
        final target = lookup!.select([row['page_id']]);
        if (target.isNotEmpty) {
          toc!.execute([row['title_text'] ?? '', target.first['n']]);
        }
      }
      if (count % 500 == 0) {
        db.execute('COMMIT');
        transaction = false;
        db.execute('BEGIN');
        transaction = true;
      }
    }
    if (cancel.existsSync()) {
      throw const FileSystemException('تم إلغاء التحميل');
    }
    if (count != m['rows']) {
      throw const FormatException('عدد الصفحات غير مطابق للفهرس');
    }
    db.execute('COMMIT');
    transaction = false;
  } catch (_) {
    if (transaction) db.execute('ROLLBACK');
    rethrow;
  } finally {
    page?.close();
    search?.close();
    lookup?.close();
    toc?.close();
  }
}
