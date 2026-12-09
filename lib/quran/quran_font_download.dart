import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'qcf_page_hashes.dart';

enum QuranFontDownloadPhase {
  idle, downloading, pausing, paused, cancelling, installing, complete, failed,
}

class QuranFontDownloadStatus {
  const QuranFontDownloadStatus(this.phase, {this.bytes = 0, this.error});

  final QuranFontDownloadPhase phase;
  final int bytes;
  final Object? error;

  double get progress => bytes / QuranFontDownload.archiveBytes;
}

class QuranFontDownload {
  QuranFontDownload._();

  static const archiveUrl = 'https://github.com/ahmed0elshafey0/Qoout/releases/download/app_files/Qoout_qcf_quran_inspection.zip';
  static const archiveSha256 = 'b8a25bc99291f563916a3a693b2458f7c5cc8d5f6be9cb3aeb8b7be94e3b4621';
  static const archiveBytes = 56437997;
  static final status = ValueNotifier(
    const QuranFontDownloadStatus(QuranFontDownloadPhase.idle),
  );
  static HttpClient? _client;
  static QuranFontDownloadPhase? _stop;
  static const _timeout = Duration(seconds: 30);
  static final needsRepair = ValueNotifier(false);
  static Future<void>? _download;
  static Directory? _installedDirectory;
  static final _loads = <int, Future<void>>{};
  static final _ready = <int>{};
  static bool ready(int page) => _ready.contains(page);
  static String _name(int page) => 'QCF4${page.toString().padLeft(3, '0')}_X-Regular.woff';

  static Future<Directory> _root() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/quran_fonts');

  static Future<Directory> _active(Directory root) async {
    final pointer = File('${root.path}/active');
    final slot = await pointer.exists() ? await pointer.readAsString() : '';
    return Directory('${root.path}/${slot == 'a' || slot == 'b' ? slot : 'qcf4'}');
  }

  static File _marker(Directory dir) => File('${dir.path}/ready-$archiveSha256');

  static Future<bool> isInstalled() async {
    final dir = await _active(await _root());
    if (needsRepair.value || !await dir.exists()) return false;
    final marker = _marker(dir);
    if (await marker.exists() && await marker.readAsString() == archiveSha256) {
      _installedDirectory = dir;
      return true;
    }
    // Adopt a complete installation from 1.6.49 once.
    for (int page = 1; page <= 604; page++) {
      final file = File('${dir.path}/${_name(page)}');
      if (!await file.exists() ||
          (await sha256.bind(file.openRead()).first).toString() != qcfPageHashes[page-1]) return false;
    }
    await _marker(dir).writeAsString(archiveSha256, flush: true);
    _installedDirectory = dir;
    return true;
  }

  static Future<File> _partialFile() async =>
      File('${(await _root()).path}/download-$archiveSha256.part');

  static Future<void> restoreProgress() async {
    if (status.value.phase != QuranFontDownloadPhase.idle || _download != null) return;
    final file = await _partialFile();
    final size = await file.exists() ? await file.length() : 0;
    if (status.value.phase == QuranFontDownloadPhase.idle &&
        _download == null && size > 0 && size <= archiveBytes) {
      status.value = QuranFontDownloadStatus(QuranFontDownloadPhase.paused, bytes: size);
    }
  }

  static Future<void> download() {
    if (status.value.phase == QuranFontDownloadPhase.cancelling) return Future.value();
    return _download ??= _runDownload().whenComplete(() => _download = null);
  }

  static void pause() {
    if (status.value.phase != QuranFontDownloadPhase.downloading) return;
    _requestStop(QuranFontDownloadPhase.pausing);
  }

  static Future<void> cancel() async {
    switch (status.value.phase) {
      case QuranFontDownloadPhase.downloading:
        _requestStop(QuranFontDownloadPhase.cancelling);
        return;
      case QuranFontDownloadPhase.paused:
      case QuranFontDownloadPhase.failed:
        status.value = QuranFontDownloadStatus(
          QuranFontDownloadPhase.cancelling, bytes: status.value.bytes,
        );
        try {
          final file = await _partialFile();
          if (await file.exists()) await file.delete();
          status.value = const QuranFontDownloadStatus(QuranFontDownloadPhase.idle);
        } catch (error) {
          status.value = QuranFontDownloadStatus(
            QuranFontDownloadPhase.failed, bytes: status.value.bytes, error: error,
          );
        }
        return;
      default:
        return;
    }
  }

  static void _requestStop(QuranFontDownloadPhase phase) {
    _stop = phase;
    status.value = QuranFontDownloadStatus(phase, bytes: status.value.bytes);
    _client?.close(force: true);
  }

  static Future<void> _runDownload() async {
    _stop = null;
    status.value = QuranFontDownloadStatus(
      QuranFontDownloadPhase.downloading, bytes: status.value.bytes,
    );
    File? file;
    try {
      file = await _partialFile();
      await file.parent.create(recursive: true);
      if (_stop == null) {
        try {
          await _fetch(file);
        } catch (error) {
          if (_stop == null && (error is SocketException || error is TimeoutException)) {
            await _fetch(file);
          } else {
            rethrow;
          }
        }
      }
      if (_stop != null) return;
      status.value = const QuranFontDownloadStatus(
        QuranFontDownloadPhase.installing, bytes: archiveBytes,
      );
      if ((await sha256.bind(file.openRead()).first).toString() != archiveSha256) {
        throw const FormatException('QCF checksum');
      }
      await _install(file, fromApk: false);
      status.value = const QuranFontDownloadStatus(
        QuranFontDownloadPhase.complete, bytes: archiveBytes,
      );
      try { await file.delete(); } on FileSystemException { /* Still verified. */ }
    } catch (error) {
      if (_stop == null) {
        if (error is FormatException && file != null) {
          try { await file.delete(); } on FileSystemException { /* Allow retry. */ }
        }
        final bytes = error is FormatException ? 0 : status.value.bytes;
        status.value = QuranFontDownloadStatus(
          QuranFontDownloadPhase.failed, bytes: bytes, error: error,
        );
      }
    } finally {
      final stop = _stop;
      _stop = null;
      if (stop == QuranFontDownloadPhase.pausing) {
        status.value = QuranFontDownloadStatus(
          QuranFontDownloadPhase.paused, bytes: status.value.bytes,
        );
      } else if (stop == QuranFontDownloadPhase.cancelling) {
        try {
          if (file != null && await file.exists()) await file.delete();
          status.value = const QuranFontDownloadStatus(QuranFontDownloadPhase.idle);
        } catch (error) {
          status.value = QuranFontDownloadStatus(
            QuranFontDownloadPhase.failed, bytes: status.value.bytes, error: error,
          );
        }
      }
    }
  }

  static Future<bool> importApk() async {
    if (_download != null || status.value.phase == QuranFontDownloadPhase.cancelling) return false;
    final path = await const MethodChannel('com.qoout/mushaf_import').invokeMethod<String>('pickApk');
    if (path == null) return false;
    final source = File(path);
    try {
      if (_download != null || status.value.phase == QuranFontDownloadPhase.cancelling) return false;
      final previousStatus = status.value;
      status.value = const QuranFontDownloadStatus(QuranFontDownloadPhase.installing);
      final installation = _install(source, fromApk: true);
      _download = installation;
      try {
        await installation;
        status.value = const QuranFontDownloadStatus(
          QuranFontDownloadPhase.complete, bytes: archiveBytes,
        );
        return true;
      } catch (_) {
        status.value = previousStatus;
        rethrow;
      } finally {
        _download = null;
      }
    } finally {
      try { if (await source.exists()) await source.delete(); } on FileSystemException { }
    }
  }

  static Future<void> _fetch(File file) async {
    var received = await file.exists() ? await file.length() : 0;
    if (received > archiveBytes) {
      await file.delete();
      received = 0;
    }
    if (_stop != null || received == archiveBytes) return;
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..autoUncompress = false;
    _client = client;
    try {
      final request = await client.getUrl(Uri.parse(archiveUrl)).timeout(_timeout);
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (received > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-');
      final response = await request.close().timeout(_timeout);
      if (_stop != null) return;
      final append = received > 0 && response.statusCode == HttpStatus.partialContent;
      if (append) {
        final range = response.headers.value('content-range');
        if (range != 'bytes $received-${archiveBytes - 1}/$archiveBytes') {
          throw const FormatException('Unexpected QCF range');
        }
      } else if (response.statusCode == HttpStatus.ok) {
        // If the origin ignores Range, safely restart the archive.
        received = 0;
      } else {
        throw HttpException('HTTP ${response.statusCode}');
      }
      if (response.contentLength >= 0 &&
          response.contentLength != archiveBytes - received) {
        throw const FormatException('Unexpected QCF length');
      }
      final output = await file.open(mode: append ? FileMode.append : FileMode.write);
      var lastUpdate = received;
      if (_stop == null) {
        status.value = QuranFontDownloadStatus(QuranFontDownloadPhase.downloading, bytes: received);
      }
      try {
        if (_stop != null) return;
        await output.setPosition(received);
        await for (final chunk in response.timeout(_timeout)) {
          if (_stop != null) break;
          if (received + chunk.length > archiveBytes) {
            throw const FormatException('QCF archive exceeded its size');
          }
          await output.writeFrom(chunk);
          received += chunk.length;
          if (_stop == null && (received - lastUpdate >= 128 * 1024 || received == archiveBytes)) {
            lastUpdate = received;
            status.value = QuranFontDownloadStatus(QuranFontDownloadPhase.downloading, bytes: received);
          }
        }
      } finally {
        await output.close();
        status.value = QuranFontDownloadStatus(
          _stop ?? QuranFontDownloadPhase.downloading, bytes: received,
        );
      }
      if (_stop == null && received != archiveBytes) {
        throw const HttpException('Incomplete Mushaf download');
      }
    } finally {
      _client = null;
      client.close(force: true);
    }
  }

  static Future<void> _install(File archive, {required bool fromApk}) async {
    final root = await _root();
    await root.create(recursive: true);
    final previous = await _active(root);
    final slot = previous.path.endsWith('/a') ? 'b' : 'a';
    final next = Directory('${root.path}/$slot');
    if (await next.exists()) await next.delete(recursive: true);
    await next.create();
    await _extractInBackground((archive.path, next.path, fromApk));
    await _marker(next).writeAsString(archiveSha256, flush: true);
    final pointer = File('${root.path}/active.new');
    await pointer.writeAsString(slot, flush: true);
    await pointer.rename('${root.path}/active');
    _installedDirectory = next;
    needsRepair.value = false;
    // The active pointer has committed. Cleanup is best effort.
    try { if (await previous.exists()) await previous.delete(recursive: true); }
    on FileSystemException { /* Recoverable leftover. */ }
  }

  static Future<void> _extractInBackground((String, String, bool) paths) =>
      Isolate.run(() => _extract(paths));

  static Future<void> _extract((String, String, bool) paths) async {
    final input = InputFileStream(paths.$1);
    try {
      final archive = ZipDecoder().decodeBuffer(input);
      for (int page = 1; page <= 604; page++) {
        final name = _name(page);
        final prefix = paths.$3 ? 'assets/flutter_assets/' : '';
        final entry = archive.findFile('${prefix}packages/qcf_quran/assets/fonts/qcf4/$name');
        if (entry == null || !entry.isFile || entry.size <= 0 || entry.size > 1024 * 1024) throw FormatException(name);
        final output = OutputFileStream('${paths.$2}/$name');
        try { entry.writeContent(output); } finally { await Future<void>.sync(() => output.close()); }
        if (sha256.convert(File('${paths.$2}/$name').readAsBytesSync()).toString() != qcfPageHashes[page - 1]) throw FormatException(name);
      }
    } on FileSystemException { rethrow; }
    on Exception { throw const FormatException('Invalid Mushaf package'); }
    finally { await Future<void>.sync(() => input.close()); }
  }

  // Both the pager and the look-ahead queue share in-flight registrations.
  static Future<void> preparePage(int page) {
    if (page < 1 || page > 604) throw RangeError.range(page, 1, 604);
    if (ready(page)) return Future<void>.value();
    return _loads.putIfAbsent(page, () => _register(page).whenComplete(() {
      _loads.remove(page);
    }));
  }

  static Future<void> loadPage(int page) async {
    try {
      await preparePage(page);
    } catch (_) {
      needsRepair.value = true;
      final dir = _installedDirectory;
      if (dir != null) {
        final marker = _marker(dir);
        try { if (await marker.exists()) await marker.delete(); } on FileSystemException { }
      }
      rethrow;
    }
  }

  static final _fontReader = _VerifiedFontReader();

  static Future<void> _register(int page) async {
    final dir = _installedDirectory ?? await _active(await _root());
    final path = '${dir.path}/${_name(page)}';
    final bytes = await _fontReader.read(path, page);
    final font = FontLoader('QCF_P${page.toString().padLeft(3, '0')}')
      ..addFont(Future.value(bytes.materialize().asByteData()));
    await font.load();
    _ready.add(page);
  }
}

// Share one short-lived worker across consecutive page turns. Isolate.run
// also forwards an unexpected worker failure to every waiting caller.
class _VerifiedFontReader {
  SendPort? _requests;
  Future<void>? _starting;
  final _pending = <int, Completer<TransferableTypedData>>{};
  int _nextId = 0;
  Timer? _idle;

  Future<TransferableTypedData> read(String path, int page) async {
    _idle?.cancel();
    if (_requests == null) await (_starting ??= _start());
    final id = _nextId++;
    final result = Completer<TransferableTypedData>();
    _pending[id] = result;
    _requests!.send((id, path, page));
    return result.future;
  }

  Future<void> _start() async {
    final replies = ReceivePort();
    final ready = Completer<void>();
    final port = replies.sendPort;
    replies.listen((message) {
      if (message is SendPort) {
        _requests = message;
        ready.complete();
        return;
      }
      final (id, payload) = message as (int, Object);
      final result = _pending.remove(id)!;
      if (payload is TransferableTypedData) {
        result.complete(payload);
      } else {
        result.completeError(payload);
      }
      if (_pending.isEmpty) {
        _idle = Timer(const Duration(seconds: 15), () {
          _requests?.send(null);
          _requests = null;
          _starting = null;
        });
      }
    });
    // Keep the isolate entry closure free of UI state and ReceivePorts.
    unawaited(_runWorker(port).then<void>((_) {
      replies.close();
    }, onError: (Object error, StackTrace stack) {
      replies.close();
      _idle?.cancel();
      _requests = null;
      _starting = null;
      if (!ready.isCompleted) ready.completeError(error, stack);
      for (final result in _pending.values) {
        result.completeError(error, stack);
      }
      _pending.clear();
    }));
    await ready.future;
  }

  static Future<void> _runWorker(SendPort port) =>
      Isolate.run(() => _serve(port));

  static Future<void> _serve(SendPort replies) async {
    final requests = ReceivePort();
    replies.send(requests.sendPort);
    try {
      await for (final message in requests) {
        if (message == null) break;
        final (id, path, page) = message as (int, String, int);
        try {
          final bytes = File(path).readAsBytesSync();
          if (sha256.convert(bytes).toString() != qcfPageHashes[page - 1]) {
            throw const FormatException('QCF page checksum');
          }
          replies.send((id, TransferableTypedData.fromList([bytes])));
        } on FileSystemException catch (error) {
          replies.send((id, error));
        } on FormatException catch (error) {
          replies.send((id, error));
        }
      }
    } finally {
      requests.close();
    }
  }
}
