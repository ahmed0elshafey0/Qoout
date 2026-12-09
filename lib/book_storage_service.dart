import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Handles the remote book manifest and the local, offline book archive store.
/// The Google Drive archive format intentionally preserves the top-level
/// directory inside each ZIP (for example: darimi/1.json).
class BookStorageService {
  BookStorageService._();
  static final BookStorageService instance = BookStorageService._();

  static const String manifestFileId =
      '1SCdLdQkkIN4SSwZFyQLYZDRNL--QtPmz';
  static const String manifestUrl =
      'https://drive.usercontent.google.com/download?id=$manifestFileId&export=download&confirm=t';

  // Stable Google Drive file ID for books_metadata.zip. The ZIP can be replaced
  // in Drive while retaining this ID, so metadata changes do not require an APK release.
  static const String defaultMetadataFileId =
      '1fOw3hjkI_pJjWJOryptprC0SKYNrdc8q';

  Future<Directory> get _supportDirectory =>
      getApplicationSupportDirectory();

  Future<Directory> get _booksRoot async {
    final root = Directory('${(await _supportDirectory).path}/books');
    if (!await root.exists()) await root.create(recursive: true);
    return root;
  }

  Future<File> get _manifestCache async =>
      File('${(await _supportDirectory).path}/books_manifest.json');

  Future<File> get _metadataArchiveCache async =>
      File('${(await _supportDirectory).path}/books_metadata.zip');

  Future<BookManifest> loadManifest() async {
    final cache = await _manifestCache;
    Object? remoteError;

    // Always try the current remote manifest first. A local cached copy keeps
    // the management screen usable when the user is temporarily offline.
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
      try {
        final request = await client.getUrl(Uri.parse(manifestUrl));
        request.followRedirects = true;
        request.maxRedirects = 8;
        request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 Qoout/1.0');
        final response = await request.close().timeout(const Duration(seconds: 30));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException('Manifest download failed (${response.statusCode}).');
        }
        final responseBytes = BytesBuilder(copy: false);
        await for (final chunk in response.timeout(const Duration(seconds: 30))) {
          if (responseBytes.length + chunk.length > 8 * 1024 * 1024) {
            throw const FormatException('Book manifest too large');
          }
          responseBytes.add(chunk);
        }
        final bytes = responseBytes.takeBytes();
        final decoded = jsonDecode(utf8.decode(bytes));
        final manifest = BookManifest.fromJson(decoded);
        await cache.parent.create(recursive: true);
        await cache.writeAsBytes(bytes, flush: true);
        return manifest;
      } finally {
        client.close(force: true);
      }
    } catch (error) {
      remoteError = error;
    }

    if (await cache.exists()) {
      try {
        return BookManifest.fromJson(
          jsonDecode(await cache.readAsString()),
        );
      } catch (_) {
        // A damaged cache is not allowed to mask the original remote error.
      }
    }

    throw Exception(
      'تعذّر تحميل فهرس الكتب من Google Drive ولا توجد نسخة محفوظة صالحة. $remoteError',
    );
  }

  /// Loads the manifest and the metadata archive as one consistent catalog
  /// snapshot. Both files are cached so the library can still open offline
  /// after the first successful online refresh.
  Future<BookCatalogSnapshot> loadCatalogSnapshot() async {
    final manifest = await loadManifest();
    final metadata = await loadMetadataCatalog(
      fileId: manifest.metadataDriveFileId,
    );
    return BookCatalogSnapshot(manifest: manifest, metadataByBook: metadata);
  }

  /// Reads only the previously cached catalog files. This method never makes
  /// a network request and is intended for the offline library screen.
  Future<BookCatalogSnapshot?> loadCachedCatalogSnapshot() async {
    final manifestFile = await _manifestCache;
    final metadataFile = await _metadataArchiveCache;
    BookManifest? manifest;
    Map<String, Map<String, dynamic>> metadata = {};

    if (await manifestFile.exists()) {
      try {
        manifest = BookManifest.fromJson(jsonDecode(await manifestFile.readAsString()));
      } catch (error) {
        debugPrint('Cached books manifest could not be parsed: $error');
      }
    }
    if (await metadataFile.exists()) {
      try {
        metadata = parseMetadataArchiveBytes(await metadataFile.readAsBytes());
      } catch (error) {
        debugPrint('Cached books metadata could not be parsed: $error');
      }
    }
    if (manifest == null && metadata.isEmpty) return null;

    manifest ??= BookManifest(
      schemaVersion: 1,
      updatedAt: '',
      metadataArchive: 'books_metadata.zip',
      metadataDriveFileId: defaultMetadataFileId,
      groups: const {
        'forties': <BookManifestEntry>[],
        'other_books': <BookManifestEntry>[],
        'the_9_books': <BookManifestEntry>[],
      },
    );
    return BookCatalogSnapshot(manifest: manifest, metadataByBook: metadata);
  }

  Future<Map<String, Map<String, dynamic>>> loadMetadataCatalog({
    required String fileId,
  }) async {
    final cache = await _metadataArchiveCache;
    Object? remoteError;

    // Refresh the small metadata archive whenever the catalog is opened or
    // manually refreshed. Replacing the Drive file while keeping its ID is
    // therefore enough to publish changed titles, authors, and chapter names.
    try {
      final bytes = await _downloadDriveBytes(fileId, maxBytes: 12 * 1024 * 1024);
      final parsed = parseMetadataArchiveBytes(bytes);
      await cache.parent.create(recursive: true);
      await cache.writeAsBytes(bytes, flush: true);
      return parsed;
    } catch (error) {
      remoteError = error;
    }

    if (await cache.exists()) {
      try {
        return parseMetadataArchiveBytes(await cache.readAsBytes());
      } catch (_) {
        // Ignore invalid cache and report the original remote error below.
      }
    }

    throw Exception(
      'تعذّر تحميل بيانات تعريف الكتب من Google Drive ولا توجد نسخة محفوظة صالحة. $remoteError',
    );
  }

  /// Decodes books_metadata.zip. Expected path format:
  /// books_metadata/<group>/<book_id>.json
  /// Public to allow unit tests to verify real metadata archive handling.
  static Map<String, Map<String, dynamic>> parseMetadataArchiveBytes(
    List<int> bytes,
  ) {
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4b) {
      throw const FormatException('The metadata download is not a ZIP archive.');
    }

    final decoded = ZipDecoder().decodeBytes(bytes);
    final result = <String, Map<String, dynamic>>{};
    const groups = {'forties', 'other_books', 'the_9_books'};

    for (final item in decoded.files) {
      if (!item.isFile) continue;
      final name = item.name.replaceAll('\\', '/');
      if (name.startsWith('/') || name.split('/').any((part) => part == '..')) {
        throw const FormatException('The metadata ZIP contains an unsafe path.');
      }
      final parts = name.split('/');
      final metadataIndex = parts.indexOf('books_metadata');
      if (metadataIndex < 0 || parts.length != metadataIndex + 3) continue;
      final group = parts[metadataIndex + 1];
      final fileName = parts[metadataIndex + 2];
      if (!groups.contains(group) || !fileName.toLowerCase().endsWith('.json')) {
        continue;
      }
      final bookId = fileName.substring(0, fileName.length - 5);
      if (!_isSafeSegmentStatic(bookId)) {
        throw FormatException('Invalid book ID in metadata archive: $bookId');
      }
      final content = item.content;
      if (content is! List<int>) continue;
      final json = jsonDecode(utf8.decode(content));
      if (json is! Map) {
        throw FormatException('Invalid metadata JSON: $name');
      }
      final row = Map<String, dynamic>.from(json);
      final metadata = row['metadata'];
      final chapters = row['chapters'];
      if (metadata is! Map || chapters is! List) {
        throw FormatException('Metadata JSON is missing metadata or chapters: $name');
      }
      final key = '$group/$bookId';
      if (result.containsKey(key)) {
        throw FormatException('Duplicate book metadata entry: $key');
      }
      result[key] = row;
    }

    if (result.isEmpty) {
      throw const FormatException('No book metadata JSON files were found in the ZIP.');
    }
    return result;
  }

  static bool _isSafeSegmentStatic(String value) =>
      value.isNotEmpty &&
      !value.contains('/') &&
      !value.contains('\\') &&
      value != '.' &&
      value != '..';

  Future<Uint8List> _downloadDriveBytes(
    String fileId, {
    required int maxBytes,
  }) async {
    if (fileId.trim().isEmpty) throw ArgumentError('Missing Google Drive file ID.');
    final uri = Uri.https(
      'drive.usercontent.google.com',
      '/download',
      {'id': fileId, 'export': 'download', 'confirm': 't'},
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 35);
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.maxRedirects = 12;
      request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 Qoout/1.0');
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Google Drive download failed (${response.statusCode}).');
      }
      if (response.contentLength > maxBytes) {
        throw const FormatException('The metadata archive is larger than the allowed size.');
      }
      final builder = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        received += chunk.length;
        if (received > maxBytes) {
          throw const FormatException('The metadata archive exceeded the allowed size.');
        }
        builder.add(chunk);
      }
      if (received == 0) throw const FormatException('The Google Drive file is empty.');
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, InstalledBookRecord>> getInstalledBooks() async {
    final result = <String, InstalledBookRecord>{};
    final root = await _booksRoot;
    for (final group in const ['forties', 'other_books', 'the_9_books']) {
      final groupDirectory = Directory('${root.path}/$group');
      if (!await groupDirectory.exists()) continue;
      await for (final entity in groupDirectory.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.qoout-install.json')) {
          continue;
        }
        try {
          final json = jsonDecode(await entity.readAsString());
          if (json is! Map<String, dynamic>) continue;
          final record = InstalledBookRecord.fromJson(json);
          final bookDirectory = Directory('${groupDirectory.path}/${record.id}');
          if (await _containsJsonFile(bookDirectory)) {
            result[record.id] = record;
          }
        } catch (_) {
          // Ignore invalid installation markers and keep other books usable.
        }
      }
    }
    return result;
  }

  Future<bool> _containsJsonFile(Directory directory) async {
    if (!await directory.exists()) return false;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
        return true;
      }
    }
    return false;
  }

  Future<List<String>> chapterFiles({
    required String group,
    required String bookId,
  }) async {
    final root = await _booksRoot;
    final directory = Directory('${root.path}/$group/$bookId');
    if (!await directory.exists()) return const [];
    final paths = <String>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
        paths.add(entity.path);
      }
    }
    paths.sort(_compareChapterPaths);
    return paths;
  }

  int _compareChapterPaths(String a, String b) {
    String name(String path) => path.split(Platform.pathSeparator).last.replaceAll('.json', '');
    final x = name(a);
    final y = name(b);
    if (x == 'introduction') return -1;
    if (y == 'introduction') return 1;
    if (x == 'all') return -1;
    if (y == 'all') return 1;
    final xi = int.tryParse(x);
    final yi = int.tryParse(y);
    if (xi != null && yi != null) return xi.compareTo(yi);
    return x.compareTo(y);
  }

  Future<void> installBook({
    required BookManifestEntry entry,
    required ValueChanged<double?> onProgress,
  }) async {
    if (!const ['forties', 'other_books', 'the_9_books'].contains(entry.group)) {
      throw ArgumentError('Unknown book group: ${entry.group}');
    }
    if (!_isSafeSegment(entry.id) ||
        !_isSafeSegment(entry.archive) ||
        !entry.archive.toLowerCase().endsWith('.zip')) {
      throw ArgumentError('Invalid book identifier or archive name.');
    }
    if (entry.driveFileId.trim().isEmpty) {
      throw ArgumentError('Missing Google Drive file ID.');
    }

    final root = await _booksRoot;
    final groupDirectory = Directory('${root.path}/${entry.group}');
    await groupDirectory.create(recursive: true);

    final temporaryDirectory = Directory(
      '${groupDirectory.path}/.${entry.id}.installing-${DateTime.now().microsecondsSinceEpoch}',
    );
    await temporaryDirectory.create(recursive: true);

    final zipFile = File('${temporaryDirectory.path}/${entry.archive}');
    try {
      await _downloadArchive(entry, zipFile, onProgress);
      onProgress(null);

      final zipHeader = await zipFile.openRead(0, 2).fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      if (zipHeader.length < 2 || zipHeader[0] != 0x50 || zipHeader[1] != 0x4b) {
        throw const FormatException(
          'Google Drive did not return a ZIP archive. Check file sharing and its ID.',
        );
      }

      final inputStream = InputFileStream(zipFile.path);
      var extractedJsonFiles = 0;
      try {
        final archive = ZipDecoder().decodeBuffer(inputStream);
        for (final item in archive.files) {
          final normalizedName = item.name.replaceAll('\\', '/');
          if (normalizedName.startsWith('/') ||
              normalizedName.split('/').any((part) => part == '..')) {
            throw const FormatException('The ZIP contains an unsafe file path.');
          }
          final outputPath = '${temporaryDirectory.path}/$normalizedName';
          if (item.isFile) {
            final output = File(outputPath);
            await output.parent.create(recursive: true);
            final outputStream = OutputFileStream(outputPath);
            try {
              item.writeContent(outputStream);
            } finally {
              outputStream.close();
            }
            if (normalizedName.startsWith('${entry.id}/') &&
                normalizedName.toLowerCase().endsWith('.json')) {
              extractedJsonFiles++;
            }
          } else {
            await Directory(outputPath).create(recursive: true);
          }
        }
      } finally {
        inputStream.close();
      }

      final extractedBookDirectory = Directory(
        '${temporaryDirectory.path}/${entry.id}',
      );
      if (extractedJsonFiles == 0 ||
          !await _containsJsonFile(extractedBookDirectory)) {
        throw FormatException(
          'The ZIP must contain a folder named ${entry.id} with its JSON files.',
        );
      }
      if (entry.group == 'forties' &&
          !await File('${extractedBookDirectory.path}/all.json').exists()) {
        throw const FormatException(
          'The Forty Hadith archive is missing all.json.',
        );
      }

      final targetDirectory = Directory('${groupDirectory.path}/${entry.id}');
      final backupDirectory = Directory(
        '${groupDirectory.path}/.${entry.id}.previous',
      );
      if (await backupDirectory.exists()) {
        await backupDirectory.delete(recursive: true);
      }
      final hadPrevious = await targetDirectory.exists();
      if (hadPrevious) await targetDirectory.rename(backupDirectory.path);

      try {
        await extractedBookDirectory.rename(targetDirectory.path);
        final marker = File(
          '${groupDirectory.path}/.${entry.id}.qoout-install.json',
        );
        await marker.writeAsString(
          jsonEncode(InstalledBookRecord(
            id: entry.id,
            group: entry.group,
            archive: entry.archive,
            driveFileId: entry.driveFileId,
            installedAt: DateTime.now().toUtc().toIso8601String(),
          ).toJson()),
          flush: true,
        );
        if (await backupDirectory.exists()) {
          await backupDirectory.delete(recursive: true);
        }
      } catch (_) {
        if (await targetDirectory.exists()) {
          await targetDirectory.delete(recursive: true);
        }
        if (hadPrevious && await backupDirectory.exists()) {
          await backupDirectory.rename(targetDirectory.path);
        }
        rethrow;
      }

      onProgress(1);
    } finally {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    }
  }

  Future<void> _downloadArchive(
    BookManifestEntry entry,
    File destination,
    ValueChanged<double?> onProgress,
  ) async {
    final uri = Uri.https(
      'drive.usercontent.google.com',
      '/download',
      {'id': entry.driveFileId, 'export': 'download', 'confirm': 't'},
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 35);
    IOSink? sink;
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.maxRedirects = 12;
      request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 Qoout/1.0');
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Book download failed (${response.statusCode}).');
      }
      final total = response.contentLength;
      var received = 0;
      sink = destination.openWrite();
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : null);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (received == 0) throw const FormatException('The downloaded ZIP is empty.');
    } finally {
      if (sink != null) await sink.close();
      client.close(force: true);
    }
  }

  Future<void> deleteBook({
    required String group,
    required String bookId,
  }) async {
    if (!_isSafeSegment(group) || !_isSafeSegment(bookId)) {
      throw ArgumentError('Invalid book path.');
    }
    final root = await _booksRoot;
    final groupDirectory = Directory('${root.path}/$group');
    final bookDirectory = Directory('${groupDirectory.path}/$bookId');
    if (await bookDirectory.exists()) {
      await bookDirectory.delete(recursive: true);
    }
    final marker = File('${groupDirectory.path}/.$bookId.qoout-install.json');
    if (await marker.exists()) await marker.delete();
  }

  bool _isSafeSegment(String value) =>
      value.isNotEmpty &&
      !value.contains('/') &&
      !value.contains('\\') &&
      value != '.' &&
      value != '..';
}

class BookManifest {
  final int schemaVersion;
  final String updatedAt;
  final String metadataArchive;
  final String metadataDriveFileId;
  final Map<String, List<BookManifestEntry>> groups;

  const BookManifest({
    required this.schemaVersion,
    required this.updatedAt,
    required this.metadataArchive,
    required this.metadataDriveFileId,
    required this.groups,
  });

  factory BookManifest.fromJson(dynamic value) {
    if (value is! Map) throw const FormatException('Invalid books manifest.');
    final rawGroups = value['groups'];
    if (rawGroups is! Map) throw const FormatException('Manifest groups are missing.');
    final groups = <String, List<BookManifestEntry>>{};
    for (final group in const ['forties', 'other_books', 'the_9_books']) {
      final rows = rawGroups[group];
      if (rows is! List) {
        throw FormatException('Manifest group $group is missing.');
      }
      final entries = rows
          .whereType<Map>()
          .map((row) => BookManifestEntry.fromJson(group, row))
          .toList(growable: false);
      if (entries.any((entry) =>
          entry.id.trim().isEmpty ||
          entry.archive.trim().isEmpty ||
          !entry.archive.toLowerCase().endsWith('.zip') ||
          entry.driveFileId.trim().isEmpty)) {
        throw FormatException('Manifest group $group contains an incomplete book entry.');
      }
      groups[group] = entries;
    }
    final ids = groups.values.expand((items) => items).map((item) => item.id).toList();
    if (ids.toSet().length != ids.length) {
      throw const FormatException('Duplicate book IDs in manifest.');
    }
    final rawMetadata = value['metadata'];
    final metadata = rawMetadata is Map ? rawMetadata : const <String, dynamic>{};
    final metadataArchive = (metadata['archive'] ?? 'books_metadata.zip').toString();
    final metadataDriveFileId =
        (metadata['driveFileId'] ?? BookStorageService.defaultMetadataFileId).toString();
    if (metadataArchive.trim().isEmpty || metadataDriveFileId.trim().isEmpty) {
      throw const FormatException('Manifest metadata archive configuration is incomplete.');
    }

    return BookManifest(
      schemaVersion: value['schemaVersion'] is int ? value['schemaVersion'] as int : 1,
      updatedAt: (value['updatedAt'] ?? '').toString(),
      metadataArchive: metadataArchive,
      metadataDriveFileId: metadataDriveFileId,
      groups: groups,
    );
  }

  List<BookManifestEntry> get allBooks =>
      groups.values.expand((items) => items).toList(growable: false);
}

class BookCatalogSnapshot {
  final BookManifest manifest;
  final Map<String, Map<String, dynamic>> metadataByBook;

  const BookCatalogSnapshot({
    required this.manifest,
    required this.metadataByBook,
  });
}

class BookManifestEntry {
  final String id;
  final String group;
  final String archive;
  final String driveFileId;

  const BookManifestEntry({
    required this.id,
    required this.group,
    required this.archive,
    required this.driveFileId,
  });

  factory BookManifestEntry.fromJson(String group, Map value) => BookManifestEntry(
        id: (value['id'] ?? '').toString(),
        group: group,
        archive: (value['archive'] ?? '').toString(),
        driveFileId: (value['driveFileId'] ?? '').toString(),
      );
}

class InstalledBookRecord {
  final String id;
  final String group;
  final String archive;
  final String driveFileId;
  final String installedAt;

  const InstalledBookRecord({
    required this.id,
    required this.group,
    required this.archive,
    required this.driveFileId,
    required this.installedAt,
  });

  factory InstalledBookRecord.fromJson(Map<String, dynamic> value) =>
      InstalledBookRecord(
        id: (value['id'] ?? '').toString(),
        group: (value['group'] ?? '').toString(),
        archive: (value['archive'] ?? '').toString(),
        driveFileId: (value['driveFileId'] ?? '').toString(),
        installedAt: (value['installedAt'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'group': group,
        'archive': archive,
        'driveFileId': driveFileId,
        'installedAt': installedAt,
      };
}
