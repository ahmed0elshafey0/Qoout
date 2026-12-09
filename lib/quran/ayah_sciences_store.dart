import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../tafsir/tafsir_catalog.dart';

enum AyahScience {
  ahkam('أحكام القرآن', 'Quranic rulings', 'ahkam'),
  gharib('غريب القرآن', 'Unfamiliar Quranic words', 'gharib'),
  asbab('أسباب النزول', 'Occasions of revelation', 'asbab-al-nuzul'),
  tajweed('التجويد', 'Tajweed', 'tajweed'),
  grammar('النحو والإعراب', 'Grammar', 'grammar-sukun'),
  vocabulary('المفردات', 'Vocabulary', 'dictionary');

  const AyahScience(this.arabic, this.english, this.icon);
  final String arabic, english, icon;
}

typedef AyahSciencePassage = ({String text, String source, String version});

class AyahSciencesStore {
  static const packFilename = 'Qoout_Ayah_Sciences_v3.zip';
  static const _url = 'https://github.com/ahmed0elshafey0/Qoout/releases/download/app_files/$packFilename';
  static const packSha256 = '9b1fc81a8082318b7bc965a61f42d850353ac656712e9fc9f715962697cb156d';
  static const packSize = 9004953;
  static const _timeout = Duration(seconds: 30);
  static List<int>? _availability;
  static Future<void>? _download;

  static Future<List<AyahScience>> availableFor(int surah, int ayah) async {
    final index = _availability ??= await _loadIndex();
    final mask = index[tafsirVerseId(surah, ayah) - 1];
    return [
      for (final section in AyahScience.values)
        if ((mask & (1 << section.index)) != 0) section,
    ];
  }

  static Future<List<int>> _loadIndex() async {
    final data = await rootBundle.load('assets/quran/ayah_sciences_index.bin');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/$packFilename');
  }

  static Future<AyahSciencePassage?> read(
    AyahScience section, int surah, int ayah,
  ) async {
    final file = await _file();
    if (!await file.exists()) return null;
    return compute(_readPassage, (file.path, '${section.name}/$surah.json', '$ayah'));
  }

  static Future<void> download() =>
      _download ??= _downloadPack().whenComplete(() => _download = null);

  static Future<void> _downloadPack() async {
    final target = await _file();
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.part');
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(Uri.parse(_url)).timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Ayah sciences download: ${response.statusCode}');
      }

      final sink = temp.openWrite();
      var received = 0;
      try {
        await sink.addStream(response.timeout(_timeout).map((chunk) {
          received += chunk.length;
          if (received > packSize) throw const FormatException('Unexpected pack size');
          return chunk;
        }));
      } finally {
        await sink.close();
      }
      final hash = await sha256.bind(temp.openRead()).first;
      if (received != packSize || hash.toString() != packSha256) {
        throw const FormatException('Ayah sciences checksum mismatch');
      }
      await temp.rename(target.path);
    } finally {
      client.close(force: true);
      if (await temp.exists()) await temp.delete();
    }
  }
}

AyahSciencePassage _readPassage((String, String, String) message) {
  final (path, member, verse) = message;
  final archive = ZipDecoder().decodeBytes(File(path).readAsBytesSync());
  final entry = archive.findFile(member);
  if (entry == null) throw const FormatException('Missing ayah sciences section');
  final json = jsonDecode(utf8.decode(entry.content as List<int>)) as Map<String, dynamic>;
  final text = (json['entries'] as Map<String, dynamic>)[verse] as String?;
  if (text == null || text.isEmpty) throw const FormatException('Missing ayah passage');
  final title = json['title'] as String;
  final author = json['author'] as String;
  return (
    text: text,
    source: author.isEmpty ? title : '$title · $author',
    version: json['version'] as String,
  );
}
