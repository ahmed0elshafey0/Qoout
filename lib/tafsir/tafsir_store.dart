import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../qoout_prefs.dart';
import 'tafsir_catalog.dart';

class TafsirFailure implements Exception {
  const TafsirFailure(this.code);
  final String code;
}

class TafsirChapter {
  const TafsirChapter(this.surah, this.bytes, this.sha);
  final int surah, bytes;
  final String sha;
  factory TafsirChapter.fromJson(Map<String, dynamic> row) => TafsirChapter(
    row['surah'] as int, row['bytes'] as int, row['sha'] as String);
}

/// Verify Git's blob digest before parsing; reject missing/duplicate ayah keys.
List<Map<String, Object>> parseTafsirChapter(Map<String, Object> payload) {
  final bytes = payload['data'] as Uint8List;
  final surah = payload['surah'] as int;
  final expectedSize = payload['bytes'] as int;
  final expectedSha = payload['sha'] as String;
  if (surah < 1 || surah > 114) throw const TafsirFailure('incomplete');
  final blob = BytesBuilder(copy: false)..add(utf8.encode('blob ${bytes.length}\u0000'))..add(bytes);
  final digest = sha1.convert(blob.takeBytes()).toString();
  if (bytes.length != expectedSize || digest != expectedSha) throw const TafsirFailure('integrity');
  final decoded = jsonDecode(utf8.decode(bytes));
  if (decoded is! List || decoded.length != quranVerseCounts[surah - 1]) {
    throw const TafsirFailure('incomplete');
  }
  final seen = <int>{};
  final rows = <Map<String, Object>>[];
  for (final row in decoded) {
    if (row is! Map || row['surah'] != surah || row['ayah'] is! int || row['text'] is! String) {
      throw const TafsirFailure('incomplete');
    }
    final ayah = row['ayah'] as int;
    if (ayah < 1 || ayah > quranVerseCounts[surah - 1] || !seen.add(ayah)) {
      throw const TafsirFailure('incomplete');
    }
    final text = (row['text'] as String).trim();
    if (text.isEmpty) throw const TafsirFailure('incomplete');
    rows.add({'verse_id': tafsirVerseId(surah, ayah), 'surah': surah, 'ayah': ayah,
      'text': text, 'hash': sha256.convert(utf8.encode(text)).toString()});
  }
  return rows;
}

class TafsirPassage {
  const TafsirPassage(this.text, this.first, this.last);
  final String text;
  final int first, last;
}

class TafsirTransfer {
  TafsirTransfer(this.edition);
  final TafsirEdition edition;
  int completedBytes = 0, chapters = 0;
  final Map<int, int> _received = {};
  final Stopwatch _clock = Stopwatch()..start();
  int _traffic = 0, _sampleTraffic = 0, _sampleAt = 0;
  double bytesPerSecond = 0;
  bool installing = false, cancelling = false;
  int get currentBytes => _received.values.fold(0, (a, b) => a + b);
  double get progress => ((completedBytes + currentBytes) / edition.bytes).clamp(0.0, 1.0).toDouble();

  bool received(int surah, int total, int delta) {
    _received[surah] = total;
    _traffic += delta;
    final now = _clock.elapsedMilliseconds;
    if (now - _sampleAt < 150) return false;
    bytesPerSecond = (_traffic - _sampleTraffic) * 1000 / (now - _sampleAt);
    _sampleTraffic = _traffic; _sampleAt = now;
    return true;
  }
  void completed(TafsirChapter chapter) {
    _received.remove(chapter.surah);
    completedBytes += chapter.bytes; chapters++;
  }
}

final tafsirStore = TafsirStore();

class TafsirStore extends ChangeNotifier {
  TafsirStore({this.directory, this.chapterLoader, this.manifestLoader,
    Future<SharedPreferences> Function()? preferences}) : _preferences = preferences ?? QoootPrefs.instance;
  final Directory? directory;
  final Future<Uint8List> Function(TafsirEdition, TafsirChapter)? chapterLoader;
  final Future<List<TafsirChapter>> Function(TafsirEdition)? manifestLoader;
  final Future<SharedPreferences> Function() _preferences;
  static const _orderKey = 'qoout_tafsir_order_v1', _hiddenKey = 'qoout_tafsir_hidden_v1';
  final Set<String> _installed = {}, _hidden = {}, _partials = {};
  final Map<String, Database> _databases = {};
  List<String> _order = tafsirCatalog.map((e) => e.id).toList();
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();
  Directory? _root;
  bool ready = false;
  String? loadError;
  TafsirTransfer? transfer;
  HttpClient? _client;
  bool _cancel = false, _failed = false;
  static const parallelDownloads = 4;
  bool isInstalled(String id) => _installed.contains(id);
  bool hasPartial(String id) => _partials.contains(id);
  bool isVisible(String id) => !_hidden.contains(id);
  List<TafsirEdition> get ordered => [for (final id in _order) tafsirCatalog.firstWhere((e) => e.id == id)];
  List<TafsirEdition> get visible => ordered.where((e) => isInstalled(e.id) && isVisible(e.id)).toList();
  String _path(TafsirEdition e, {bool partial = false}) =>
    '${_root!.path}/${e.id}-${e.version}${partial ? '.partial' : ''}.sqlite';

  Future<void> load() => _loading ??= _load().catchError((Object error) {
    _loading = null; loadError = 'storage'; notifyListeners(); throw error;
  });

  Future<void> _load() async {
    _root = directory ?? Directory('${(await getApplicationSupportDirectory()).path}/tafsir');
    await _root!.create(recursive: true);
    final prefs = await _preferences();
    final saved = prefs.getStringList(_orderKey) ?? [];
    final ids = tafsirCatalog.map((e) => e.id).toSet();
    _order = {...saved.where(ids.contains), ...ids}.toList();
    _hidden.addAll((prefs.getStringList(_hiddenKey) ?? []).where(ids.contains));
    await _scanInstalled();
    ready = true; loadError = null; notifyListeners();
  }

  Future<void> refreshAfterImport() async {
    await load();
    await _scanInstalled();
    notifyListeners();
  }

  Future<void> _scanInstalled() async {
    for (final e in tafsirCatalog) {
      if (await File(_path(e, partial: true)).exists()) _partials.add(e.id);
      if (_installed.contains(e.id) || !await File(_path(e)).exists()) continue;
      Database? opened;
      try {
        opened = await openDatabase(_path(e), readOnly: true);
        final meta = await opened.query('metadata', where: 'key = ?', whereArgs: ['complete']);
        if (meta.length == 1 && meta.first['value'] == e.version) {
          _installed.add(e.id); _databases[e.id] = opened; opened = null;
        }
      } catch (_) { /* Invalid files are never marked downloaded. */ }
      finally { try { await opened?.close(); } catch (_) {} }
    }
  }

  Future<void> _savePreferences() {
    final order = List<String>.from(_order), hidden = List<String>.from(_hidden);
    final next = _writes.catchError((Object _) {}).then((_) async {
      final prefs = await _preferences();
      if (!await prefs.setStringList(_orderKey, order) || !await prefs.setStringList(_hiddenKey, hidden)) {
        throw const TafsirFailure('storage');
      }
    });
    _writes = next; return next;
  }

  Future<void> setVisible(String id, bool visible) async {
    await load();
    if (visible) { _hidden.remove(id); } else { _hidden.add(id); }
    notifyListeners(); await _savePreferences();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    await load();
    if (newIndex > oldIndex) newIndex--;
    final item = _order.removeAt(oldIndex); _order.insert(newIndex, item);
    notifyListeners(); await _savePreferences();
  }

  Future<List<TafsirChapter>> _specs(TafsirEdition e) async {
    if (manifestLoader != null) return manifestLoader!(e);
    final manifest = jsonDecode(await rootBundle.loadString('assets/tafsir/download_manifest.json')) as Map;
    if (manifest['release'] != e.version) throw const TafsirFailure('integrity');
    return [for (final row in (manifest['editions'] as Map)[e.id] as List)
      TafsirChapter.fromJson(Map<String, dynamic>.from(row as Map))];
  }

  Future<Uint8List> _fetch(TafsirEdition edition, TafsirChapter chapter) async {
    if (chapterLoader != null) return chapterLoader!(edition, chapter);
    final urls = [
      'https://raw.githubusercontent.com/spa5k/tafsir_api/${edition.version}/tafsir/${edition.slug}/${chapter.surah}.json',
      'https://cdn.jsdelivr.net/gh/spa5k/tafsir_api@${edition.version}/tafsir/${edition.slug}/${chapter.surah}.json',
    ];
    // Reuse connections for the entire book instead of a TLS handshake per surah.
    final client = _client ??= (HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..maxConnectionsPerHost = parallelDownloads);
    Object? last;
    for (final url in urls) {
      if (_cancel) throw const TafsirFailure('cancelled');
      if (_failed) throw const TafsirFailure('network');
      transfer!.received(chapter.surah, 0, 0);
      HttpClientRequest? request;
      try {
        request = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 25));
        final response = await request.close().timeout(const Duration(seconds: 25));
        if (response.statusCode != 200) {
          await response.drain<void>().timeout(const Duration(seconds: 10));
          throw const TafsirFailure('network');
        }
        final data = BytesBuilder(copy: false);
        await for (final chunk in response.timeout(const Duration(seconds: 35))) {
          if (_cancel) throw const TafsirFailure('cancelled');
          if (_failed) throw const TafsirFailure('network');
          data.add(chunk);
          if (data.length > chapter.bytes) throw const TafsirFailure('integrity');
          if (transfer!.received(chapter.surah, data.length, chunk.length)) notifyListeners();
        }
        return data.takeBytes();
      } catch (error) { request?.abort(); last = error; }
    }
    if (_cancel) throw const TafsirFailure('cancelled');
    if (last is TafsirFailure) throw last;
    throw const TafsirFailure('network');
  }

  Future<void> _importChapter(Database database, TafsirChapter chapter, List<Map<String, Object>> rows) async {
    await database.transaction((txn) async {
      final unique = <String, String>{for (final row in rows) row['hash'] as String: row['text'] as String};
      final passages = txn.batch();
      for (final entry in unique.entries) {
        passages.insert('passages', {'hash': entry.key, 'text': entry.value}, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await passages.commit(noResult: true);
      final hashes = unique.keys.toList();
      final ids = {for (final row in await txn.query('passages', columns: ['id', 'hash'],
        where: 'hash IN (${List.filled(hashes.length, '?').join(',')})', whereArgs: hashes))
        row['hash'] as String: row['id'] as int};
      final entries = txn.batch();
      for (final row in rows) {
        entries.insert('entries', {'verse_id': row['verse_id'], 'surah': row['surah'],
          'ayah': row['ayah'], 'passage': ids[row['hash']]!}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      entries.insert('chapters', {'surah': chapter.surah, 'sha': chapter.sha}, conflictAlgorithm: ConflictAlgorithm.replace);
      await entries.commit(noResult: true);
    });
  }

  void cancelDownload() {
    _cancel = true; transfer?.cancelling = true; _client?.close(force: true); notifyListeners();
  }

  Future<void> download(TafsirEdition e) async {
    await load();
    if (transfer != null || isInstalled(e.id)) return;
    _cancel = false; _failed = false; final job = TafsirTransfer(e); transfer = job; notifyListeners();
    Database? db;
    try {
      final specs = await _specs(e);
      if (specs.length != 114 || specs.map((s) => s.surah).toSet().length != 114 ||
          specs.any((s) => s.surah < 1 || s.surah > 114 || s.bytes <= 0 || !RegExp(r'^[0-9a-f]{40}$').hasMatch(s.sha)) ||
          specs.fold<int>(0, (total, s) => total + s.bytes) != e.bytes) {
        throw const TafsirFailure('integrity');
      }
      db = await openDatabase(_path(e, partial: true), version: 1, onCreate: (db, version) async {
        await db.execute('CREATE TABLE passages (id INTEGER PRIMARY KEY, hash TEXT UNIQUE NOT NULL, text TEXT NOT NULL)');
        await db.execute('CREATE TABLE entries (verse_id INTEGER PRIMARY KEY, surah INTEGER NOT NULL, ayah INTEGER NOT NULL, passage INTEGER NOT NULL)');
        await db.execute('CREATE TABLE chapters (surah INTEGER PRIMARY KEY, sha TEXT NOT NULL)');
        await db.execute('CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      });
      final done = {for (final row in await db.query('chapters')) row['surah'] as int: row['sha'] as String};
      final pending = <TafsirChapter>[];
      for (final chapter in specs) {
        if (done[chapter.surah] == chapter.sha) { job.completed(chapter); }
        else { pending.add(chapter); }
      }
      notifyListeners();
      final database = db;
      var next = 0;
      Object? failure;
      Future<void> writes = Future<void>.value();
      Future<void> worker() async {
        while (!_cancel && !_failed && next < pending.length) {
          final chapter = pending[next++];
          try {
            final bytes = await _fetch(e, chapter);
            if (_cancel || _failed) return;
            final rows = await compute(parseTafsirChapter, <String, Object>{
              'data': bytes, 'surah': chapter.surah, 'bytes': chapter.bytes, 'sha': chapter.sha});
            if (_cancel || _failed) return;
            // Network workers remain independent; only SQLite commits are serialized.
            final write = writes.then((_) async {
              if (_cancel || _failed) return;
              await _importChapter(database, chapter, rows);
              job.completed(chapter); notifyListeners();
            });
            writes = write.catchError((Object error) {
              failure ??= error; _failed = true; _client?.close(force: true);
            });
            await write;
          } catch (error) {
            if (!_cancel) { failure ??= error; _failed = true; _client?.close(force: true); }
            return;
          }
        }
      }
      final workers = pending.length < parallelDownloads ? pending.length : parallelDownloads;
      await Future.wait(List.generate(workers, (_) => worker()));
      await writes;
      if (_cancel) throw const TafsirFailure('cancelled');
      if (failure != null) throw failure!;
      job.installing = true; notifyListeners();
      final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM entries'));
      if (count != 6236) throw const TafsirFailure('incomplete');
      await db.insert('metadata', {'key': 'complete', 'value': e.version}, conflictAlgorithm: ConflictAlgorithm.replace);
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      await db.close(); db = null;
      // Only a complete, validated database acquires the installed filename.
      await File(_path(e, partial: true)).rename(_path(e));
      _databases[e.id] = await openDatabase(_path(e), readOnly: true);
      _installed.add(e.id); _partials.remove(e.id); _hidden.remove(e.id); await _savePreferences();
    } on TafsirFailure { rethrow; }
    catch (_) { if (_cancel) throw const TafsirFailure('cancelled'); throw const TafsirFailure('storage'); }
    finally {
      try { await db?.close(); } catch (_) { /* Always release transfer UI state. */ }
      _client?.close(force: true); _client = null;
      try {
        if (await File(_path(e, partial: true)).exists()) { _partials.add(e.id); }
        else { _partials.remove(e.id); }
      } catch (_) { /* Keep the original transfer failure. */ }
      transfer = null; notifyListeners();
    }
  }

  Future<TafsirPassage?> passage(TafsirEdition e, int surah, int ayah) async {
    await load();
    if (!isInstalled(e.id)) return null;
    final db = _databases[e.id]!;
    final id = tafsirVerseId(surah, ayah);
    final rows = await db.rawQuery('SELECT p.id, p.text FROM entries e JOIN passages p ON p.id=e.passage WHERE e.verse_id=?', [id]);
    if (rows.isEmpty || (rows.single['text'] as String).isEmpty) return null;
    final group = rows.single['id'];
    final left = Sqflite.firstIntValue(await db.rawQuery('SELECT MAX(verse_id) FROM entries WHERE verse_id < ? AND passage != ?', [id, group])) ?? 0;
    final right = Sqflite.firstIntValue(await db.rawQuery('SELECT MIN(verse_id) FROM entries WHERE verse_id > ? AND passage != ?', [id, group])) ?? 6237;
    return TafsirPassage(rows.single['text'] as String, left + 1, right - 1);
  }

  Future<void> delete(TafsirEdition e) async {
    await load();
    if (transfer?.edition.id == e.id) throw const TafsirFailure('busy');
    await _databases.remove(e.id)?.close();
    await deleteDatabase(_path(e)); await deleteDatabase(_path(e, partial: true));
    _installed.remove(e.id); _partials.remove(e.id); _hidden.remove(e.id); notifyListeners(); await _savePreferences();
  }

  Future<void> close() async {
    for (final db in _databases.values) { await db.close(); }
    _databases.clear();
  }
}
