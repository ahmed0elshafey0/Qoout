import 'dart:convert';
import 'dart:io';

Future<void> atomicBookJson(File target, Object? data) async {
  await target.parent.create(recursive: true);
  final temp = File(
    '${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(target.path);
  } finally {
    if (await temp.exists()) await temp.delete();
  }
}

/// An unfinished journal rolls back to the previous database/record pair.
class BookInstallTransactions {
  BookInstallTransactions(this.root);
  final Directory root;
  final _active = <String>{};
  Future<void>? _recovery;
  File _f(String key, String suffix) => File('${root.path}/$key$suffix');
  Future<void> _remove(File f) async {
    if (await f.exists()) await f.delete();
  }

  Future<void> recoverAll() => _recovery ??= () async {
        try {
          await root.create(recursive: true);
          await for (final e in root.list()) {
            if (e is File && e.path.endsWith('.installing.json')) {
              final key = e.path
                  .split(Platform.pathSeparator)
                  .last
                  .replaceFirst('.installing.json', '');
              if (!_active.contains(key)) await _recover(key);
            }
          }
        } finally {
          _recovery = null;
        }
      }();
  Future<void> _recover(String key) async {
    final journal = _f(key, '.installing.json');
    if (!await journal.exists()) return;
    final state = jsonDecode(await journal.readAsString()) as Map;
    for (final p in [
      ('.db', '.previous.db', 'database'),
      ('.installed.json', '.previous.json', 'record'),
    ]) {
      final target = _f(key, p.$1), backup = _f(key, p.$2);
      if (await backup.exists()) {
        await _remove(target);
        await backup.rename(target.path);
      } else if (state[p.$3] != true) {
        await _remove(target);
      }
    }
    await _remove(_f(key, '.next.json'));
    await _remove(_f(key, '.partial.db'));
    await _remove(journal);
  }

  Future<void> commit(
    String key,
    File database,
    Map<String, dynamic> record,
  ) async {
    if (!_active.add(key)) throw StateError('Book is being installed');
    final target = _f(key, '.db'),
        marker = _f(key, '.installed.json'),
        journal = _f(key, '.installing.json'),
        oldDb = _f(key, '.previous.db'),
        oldRecord = _f(key, '.previous.json'),
        next = _f(key, '.next.json');
    try {
      await _recover(key);
      await _remove(oldDb);
      await _remove(oldRecord);
      await atomicBookJson(next, record);
      final hadDb = await target.exists(), hadRecord = await marker.exists();
      await atomicBookJson(journal, {
        'version': 1,
        'database': hadDb,
        'record': hadRecord,
      });
      if (hadDb) await target.rename(oldDb.path);
      if (hadRecord) await marker.rename(oldRecord.path);
      await database.rename(target.path);
      await next.rename(marker.path);
      await journal.delete();
      await _remove(oldDb);
      await _remove(oldRecord);
    } catch (_) {
      await _recover(key);
      rethrow;
    } finally {
      _active.remove(key);
    }
  }
}
