import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/book_storage_service.dart';
import 'package:qoout/hadith_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('metadata ZIP contains all 17 books in the original three groups', () async {
    final bytes = await File('test/fixtures/books_metadata.zip').readAsBytes();
    final metadata = BookStorageService.parseMetadataArchiveBytes(bytes);

    expect(metadata, hasLength(17));
    expect(metadata.keys.where((key) => key.startsWith('forties/')), hasLength(3));
    expect(metadata.keys.where((key) => key.startsWith('other_books/')), hasLength(5));
    expect(metadata.keys.where((key) => key.startsWith('the_9_books/')), hasLength(9));
  });

  test('book metadata parser preserves Arabic and English titles and chapter names', () async {
    final bytes = await File('test/fixtures/books_metadata.zip').readAsBytes();
    final metadata = BookStorageService.parseMetadataArchiveBytes(bytes);
    const entry = BookManifestEntry(
      id: 'bukhari',
      group: 'the_9_books',
      archive: 'bukhari.zip',
      driveFileId: 'test-drive-id',
    );
    final book = HadithBook.fromMetadata(entry, metadata['the_9_books/bukhari']!);

    expect(book.title, isNotEmpty);
    expect(book.englishTitle, isNotEmpty);
    expect(book.chapters, isNotEmpty);
    expect(book.chapters[1]?.arabic, isNotEmpty);
    expect(book.chapters[1]?.english, isNotEmpty);
  });

  test('manifest supports the default metadata ZIP ID and dynamic book entries', () {
    final manifest = BookManifest.fromJson({
      'schemaVersion': 1,
      'updatedAt': '2026-11-10T00:00:00Z',
      'groups': {
        'forties': [
          {'id': 'nawawi40', 'archive': 'nawawi40.zip', 'driveFileId': 'forties-id'}
        ],
        'other_books': [
          {'id': 'future_book', 'archive': 'future_book.zip', 'driveFileId': 'future-id'}
        ],
        'the_9_books': []
      }
    });

    expect(manifest.metadataArchive, 'books_metadata.zip');
    expect(manifest.metadataDriveFileId, BookStorageService.defaultMetadataFileId);
    expect(manifest.allBooks, hasLength(2));
  });
}
