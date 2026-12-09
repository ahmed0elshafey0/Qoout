import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';

import 'book_database.dart';
import 'book_cache.dart';
import 'book_files.dart';

const _repo = 'https://huggingface.co';
const _dataset = 'hozifa1/islamic_books';

class IslamicBookStore extends ChangeNotifier {
  static final instance = IslamicBookStore();
  final Map<String, double> progress = {};
  final Map<String, HttpClient> _clients = {};
  final Set<String> _cancelled = {};
  final Map<String, String> _cancelMarkers = {};
  final Map<String, Future<void>> _cancelWrites = {};
  int _installSequence = 0;
  Future<BookCatalogCache>? _cache;
  Future<BookInstallTransactions>? _transactions;
  Future<BookCatalogCache> get cache =>
      _cache ??= root.then(BookCatalogCache.new);
  Future<BookInstallTransactions> get transactions =>
      _transactions ??= root.then(BookInstallTransactions.new);
  Future<Directory> get root async {
    final d = Directory(
      '${(await getApplicationSupportDirectory()).path}/shamela_books_v1',
    );
    await d.create(recursive: true);
    return d;
  }

  String key(String path) => sha256.convert(utf8.encode(path)).toString();
  Future<File> file(String name) async => File('${(await root).path}/$name');
  Uri resolve(String path, String revision) => Uri.parse(
    '$_repo/datasets/$_dataset/resolve/$revision/',
  ).resolveUri(Uri(path: path));
  Future<List<int>> get(Uri u, {HttpClient? client}) async {
    final c = client ?? HttpClient();
    c.connectionTimeout = const Duration(seconds: 25);
    try {
      final req = await c.getUrl(u);
      req.maxRedirects = 12;
      final res = await req.close().timeout(const Duration(seconds: 40));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final bytes = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 40))) {
        bytes.addAll(chunk);
        if (bytes.length > 16 * 1024 * 1024) {
          throw const FormatException('Metadata too large');
        }
      }
      return bytes;
    } finally {
      if (client == null) c.close(force: true);
    }
  }

  Future<dynamic> cached(String path, {bool refresh = false}) async {
    return (await cache).get(path, () async {
      dynamic data;
      if (path.endsWith('.json')) {
        data = jsonDecode(utf8.decode(await get(resolve(path, 'main'))));
      } else {
        final rows = <dynamic>[];
        Uri? next = Uri.parse(
          '$_repo/api/datasets/$_dataset/tree/main/${Uri(path: path).toString()}?recursive=false&expand=false&limit=100',
        );
        final c = HttpClient()..connectionTimeout = const Duration(seconds: 25);
        try {
          final visited = <Uri>{};
          while (next != null) {
            if (!visited.add(next) || visited.length > 1000) {
              throw const FormatException('Invalid catalog pagination');
            }
            final r = await (await c.getUrl(
              next,
            )).close().timeout(const Duration(seconds: 40));
            if (r.statusCode != 200) {
              throw HttpException('HTTP ${r.statusCode}');
            }
            final bytes = <int>[];
            await for (final chunk in r.timeout(const Duration(seconds: 40))) {
              if (bytes.length + chunk.length > 4 * 1024 * 1024) {
                throw const FormatException('Catalog page too large');
              }
              bytes.addAll(chunk);
            }
            rows.addAll(jsonDecode(utf8.decode(bytes)) as List);
            final link = r.headers.value('link');
            final match = link == null
                ? null
                : RegExp(r'<([^>]+)>; rel="next"').firstMatch(link);
            next = match == null ? null : Uri.parse(match.group(1)!);
            if (next != null && next.host != 'huggingface.co') {
              throw const FormatException('Unexpected pagination host');
            }
          }
        } finally {
          c.close(force: true);
        }
        data = rows;
      }
      if (data is Map && path.endsWith('/book_metadata.json')) {
        data['_catalog_path'] = path.substring(
          0,
          path.length - '/book_metadata.json'.length,
        );
      }
      return data;
    }, refresh: refresh);
  }

  Future<List<Map<String, dynamic>>> installed() async {
    await (await transactions).recoverAll();
    final result = <Map<String, dynamic>>[];
    await for (final e in (await root).list()) {
      if (e is File && e.path.endsWith('.installed.json')) {
        try {
          final m = Map<String, dynamic>.from(
            jsonDecode(await e.readAsString()),
          );
          if (await (await file('${key(m['path'])}.db')).exists()) {
            result.add(m);
          }
        } catch (_) {}
      }
    }
    return result;
  }

  Future<void> remove(Map<String, dynamic> book) async {
    final k = key(book['path']);
    for (final ext in ['.db', '.db-wal', '.db-shm', '.installed.json']) {
      final f = await file('$k$ext');
      if (await f.exists()) await f.delete();
    }
    notifyListeners();
  }

  void cancel(String path) {
    final marker = _cancelMarkers[path];
    if (marker == null || _cancelled.contains(path)) return;
    _cancelled.add(path);
    _clients[path]?.close(force: true);
    _cancelWrites[path] = () async {
      try {
        await (await file(marker)).writeAsString('cancel', flush: true);
      } catch (error) {
        // The in-memory flag still prevents committing a cancelled download.
        debugPrint('Cannot write book cancellation marker: $error');
      }
    }();
  }

  Future<void> install(String path, Map<String, dynamic> metadata) async {
    if (progress.containsKey(path)) return;
    _cancelled.remove(path);
    final marker =
        '${key(path)}.${DateTime.now().microsecondsSinceEpoch}.${++_installSequence}.cancel';
    _cancelMarkers[path] = marker;
    progress[path] = 0;
    notifyListeners();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    _clients[path] = c;
    Database? db;
    final k = key(path);
    File? part;
    File? cancellation;
    try {
      part = await file('$k.partial.db');
      cancellation = await file(marker);
      if (await cancellation.exists()) await cancellation.delete();
      await (await transactions).recoverAll();
      final info =
          jsonDecode(
                utf8.decode(
                  await get(
                    Uri.parse(
                      '$_repo/api/datasets/$_dataset/revision/main?expand[]=sha',
                    ),
                  ),
                ),
              )
              as Map;
      final rev = info['sha'] as String;
      final manifest =
          jsonDecode(
                utf8.decode(await get(resolve('$path/manifest.json', rev))),
              )
              as Map;
      final files = (manifest['files'] as List).whereType<Map>().toList();
      if (await part.exists()) await part.delete();
      db = await openDatabase(
        part.path,
        version: 1,
        onCreate: (d, v) async {
          await d.execute(
            'CREATE TABLE pages(n INTEGER PRIMARY KEY, source_id INTEGER, part TEXT, page TEXT, body TEXT)',
          );
          await d.execute(
            'CREATE INDEX pages_source_id_idx ON pages(source_id)',
          );
          await d.execute('CREATE TABLE toc(title TEXT, n INTEGER)');
          await d.execute('CREATE VIRTUAL TABLE search USING fts5(text)');
        },
      );
      var received = 0;
      final total = files.fold<int>(
        0,
        (n, f) => n + (f['bytes'] as num).toInt(),
      );
      for (final name in ['book_metadata.json', 'pages.jsonl', 'toc.jsonl']) {
        final spec = files.firstWhere((f) => f['path'] == name);
        final tmp = await file('$k.$name.part');
        try {
          final res = await (await c.getUrl(
            resolve('$path/$name', rev),
          )).close().timeout(const Duration(seconds: 40));
          if (res.statusCode != 200) {
            throw HttpException('HTTP ${res.statusCode}');
          }
          final sink = tmp.openWrite();
          var count = 0;
          try {
            await for (final bytes in res.timeout(
              const Duration(seconds: 45),
            )) {
              if (count + bytes.length > (spec['bytes'] as num).toInt()) {
                throw const FormatException('حجم الملف أكبر من المتوقع');
              }
              sink.add(bytes);
              count += bytes.length;
              received += bytes.length;
              // The list shows an indeterminate spinner. Notify it at the
              // start and end of installation, not for each network chunk.
              progress[path] = (received / total).clamp(0, 1);
            }
          } finally {
            await sink.close();
          }
          if (count != (spec['bytes'] as num).toInt() ||
              (await sha256.bind(tmp.openRead()).first).toString() !=
                  spec['sha256']) {
            throw const FormatException('فشل التحقق من سلامة الكتاب');
          }
          if (name == 'book_metadata.json') {
            metadata = Map<String, dynamic>.from(
              jsonDecode(await tmp.readAsString()),
            );
          } else {
            await db.importJsonl(
              tmp.path,
              name,
              (spec['rows'] as num).toInt(),
              cancellation.path,
            );
          }
        } finally {
          if (await tmp.exists()) await tmp.delete();
        }
      }
      final count =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM pages'),
          ) ??
          0;
      if (count != manifest['page_count']) {
        throw const FormatException('الكتاب غير مكتمل');
      }
      await db.close();
      db = null;
      if (_cancelled.contains(path)) {
        throw const HttpException('تم إلغاء التحميل');
      }
      await (await transactions).commit(k, part, {
        ...metadata,
        'path': path,
        'revision': rev,
        'page_count': count,
      });
    } finally {
      try {
        await _cancelWrites[path];
        await db?.close();
        if (part != null && await part.exists()) await part.delete();
        if (cancellation != null && await cancellation.exists()) {
          await cancellation.delete();
        }
      } finally {
        c.close(force: true);
        _clients.remove(path);
        _cancelMarkers.remove(path);
        _cancelWrites.remove(path);
        _cancelled.remove(path);
        progress.remove(path);
        notifyListeners();
      }
    }
  }
}
