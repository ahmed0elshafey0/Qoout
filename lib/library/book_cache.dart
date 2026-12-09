import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'book_files.dart';

class BookCatalogCache {
  BookCatalogCache(this.root);
  final Directory root;
  final _pending = <String, Future<dynamic>>{};
  Future<void> _indexWork = Future.value();
  int _indexUpdates = 0;
  bool _dirty = false;
  File get _indexFile => File('${root.path}/catalog_index_v1.json');
  File get _dirtyMarker => File('${root.path}/catalog_index_dirty');
  Map<String, Map<String, dynamic>>? _catalog;
  File file(String path) =>
      File('${root.path}/cache_${sha256.convert(utf8.encode(path))}.json');
  static dynamic unwrap(dynamic data) =>
      data is Map && data['cache_schema'] == 1 ? data['data'] : data;
  bool _valid(String path, dynamic value) {
    if (!path.endsWith('.json')) return value is List;
    if (value is! Map) return false;
    if (path.endsWith('/manifest.json')) {
      return value['files'] is List && value['page_count'] is num;
    }
    if (path.endsWith('/book_metadata.json')) {
      return value['title_ar'] is String;
    }
    return true;
  }

  Future<dynamic> _read(String path) async {
    try {
      final v = unwrap(jsonDecode(await file(path).readAsString()));
      return _valid(path, v) ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> get(
    String path,
    Future<dynamic> Function() fetch, {
    bool refresh = false,
  }) =>
      _pending.putIfAbsent(path, () async {
        try {
          final old = await _read(path);
          if (old != null && !refresh) return old;
          try {
            final v = await fetch();
            if (!_valid(path, v)) {
              throw const FormatException('Invalid metadata');
            }
            await atomicBookJson(file(path), {
              'cache_schema': 1,
              'stored_at': DateTime.now().toUtc().toIso8601String(),
              'data': v,
            });
            await _index(path, v);
            return v;
          } catch (_) {
            if (old != null) return old;
            rethrow;
          }
        } finally {
          _pending.remove(path);
        }
      });
  Future<void> _readCatalog() async {
    if (_catalog != null) return;
    final found = <String, Map<String, dynamic>>{};
    try {
      if (await _dirtyMarker.exists()) {
        _dirty = true;
        throw const FormatException('Rebuild interrupted index');
      }
      final list = jsonDecode(
        await File('${root.path}/catalog_index_v1.json').readAsString(),
      ) as List;
      for (final row in list) {
        final m = Map<String, dynamic>.from(row);
        found[m['_catalog_path'] as String] = m;
      }
    } catch (_) {
      if (await root.exists()) {
        await for (final e in root.list()) {
          if (e is File &&
              e.path.split(Platform.pathSeparator).last.startsWith('cache_')) {
            try {
              final m = unwrap(jsonDecode(await e.readAsString()));
              if (m is Map && m['_catalog_path'] is String) {
                found[m['_catalog_path']] = Map<String, dynamic>.from(m);
              }
            } catch (_) {}
          }
        }
      }
    }
    _catalog = found;
  }

  Future<List<Map<String, dynamic>>> catalog() async {
    final done = _indexWork.then((_) async {
      await _readCatalog();
      await _flushIndex();
    });
    _indexWork = done.catchError((Object _) {});
    await done;
    return _catalog!.values.map((m) => Map<String, dynamic>.from(m)).toList();
  }

  Future<void> _flushIndex() async {
    if (_dirty || !await _indexFile.exists()) {
      await atomicBookJson(_indexFile, _catalog!.values.toList());
      if (await _dirtyMarker.exists()) await _dirtyMarker.delete();
      _dirty = false;
      _indexUpdates = 0;
    }
  }

  Future<void> _index(String path, dynamic value) async {
    if (!path.endsWith('/book_metadata.json') &&
        !path.endsWith('/manifest.json')) {
      return;
    }
    final done = _indexWork.then((_) async {
      await _readCatalog();
      final key = path.substring(0, path.lastIndexOf('/'));
      if (path.endsWith('/book_metadata.json')) {
        _catalog![key] = {
          ...?_catalog![key],
          ...Map<String, dynamic>.from(value as Map),
          '_catalog_path': key,
        };
      } else if (_catalog!.containsKey(key)) {
        _catalog![key]!['page_count'] = value['page_count'];
        _catalog![key]!['bytes'] = (value['files'] as List).fold<int>(
          0,
          (n, f) => n + (f['bytes'] as num).toInt(),
        );
      }
      if (!_dirty) {
        await _dirtyMarker.writeAsString('dirty', flush: true);
        _dirty = true;
      }
      _indexUpdates++;
      if (_indexUpdates >= 40) await _flushIndex();
    });
    _indexWork = done.catchError((Object _) {});
    try {
      await done;
    } catch (_) {
      /* The optional index must not prevent using valid metadata. */
    }
  }
}
