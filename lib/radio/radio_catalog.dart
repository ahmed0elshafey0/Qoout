import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class IslamicRadioStation {
  final int id;
  final String name, url;
  const IslamicRadioStation(this.id, this.name, this.url);
}

/// Egyptian Holy Quran Radio from Cairo, through an independent HTTPS
/// audio relay listed by public radio directories.  Unlike the previous stream
/// URL this endpoint serves audio/mpeg directly instead of redirecting to a
/// short-lived tokenized URL. It is NOT an official Egyptian broadcaster API
/// or a guaranteed-availability feed. The card works even if MP3Quran fails.
const egyptianQuranRadioStation = IslamicRadioStation(
  -200,
  'إذاعة القرآن الكريم من القاهرة',
  'https://radio.xecod.com/station/quran-cairo',
);

/// Data shape from MP3Quran v3: {"radios":[{"id":10,"name":"...","url":"https://..."}]}.
/// Reject invalid streams rather than guessing their addresses.
List<IslamicRadioStation> parseRadioStations(Object? response) {
  if (response is! Map) throw const FormatException('Malformed radio response');
  final records = response['radios'];
  if (records is! List) throw const FormatException('Missing radios array');
  final stations = <IslamicRadioStation>[];
  final seen = <String>{};
  for (final row in records) {
    if (row is! Map) continue;
    final name = row['name']?.toString().trim() ?? '';
    final url = row['url']?.toString().trim() ?? '';
    final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || uri.scheme != 'https' || uri.host.isEmpty) continue;
    if (!seen.add(url)) continue;
    final id = int.tryParse(row['id']?.toString() ?? '') ?? stations.length;
    stations.add(IslamicRadioStation(id, name, url));
  }
  return stations;
}

/// MP3Quran supplies stream names/URLs, not categories. These are Qoout
/// browse groups derived from the public station names, not API taxonomy.
enum RadioCategory { live, quran, readers, knowledge }

extension RadioCategoryDetails on RadioCategory {
  String get titleAr => switch (this) {
    RadioCategory.live => 'الراديو اللايف',
    RadioCategory.quran => 'إذاعات القرآن الكريم',
    RadioCategory.readers => 'إذاعات القرّاء',
    RadioCategory.knowledge => 'التفسير والأذكار',
  };
  String get titleEn => switch (this) {
    RadioCategory.live => 'Live radio',
    RadioCategory.quran => 'Quran radio',
    RadioCategory.readers => 'Reciters',
    RadioCategory.knowledge => 'Tafsir & adhkar',
  };
}

String _normalizeRadioName(String name) => name.toLowerCase()
    .replaceAll(RegExp(r'[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[\u064b-\u065f\u0670]'), '');

/// All stations in the live section are live streams. The other groups
/// make browsing easier without promising any genre metadata from MP3Quran.
List<IslamicRadioStation> stationsInRadioCategory(
    List<IslamicRadioStation> stations, RadioCategory category) {
  if (category == RadioCategory.live) return List.unmodifiable(stations);
  return List.unmodifiable(stations.where((station) {
    final name = _normalizeRadioName(station.name);
    final knowledge = RegExp(r'تفسير|تدبر|اذكار|رقيه|دعاء|ادعيه|حديث|احاديث|فتاوي|فقه|سنه|محاضرات|دروس|الرقية|التراويح').hasMatch(name);
    final quran = !knowledge && RegExp(r'القران|مصحف|الحرمين|تلاوات|سور القران|الحرم المكي|الحرم المدني').hasMatch(name);
    return switch (category) {
      RadioCategory.live => true,
      RadioCategory.quran => quran,
      RadioCategory.knowledge => knowledge,
      RadioCategory.readers => !knowledge && !quran,
    };
  }));
}

class IslamicRadioCatalog {
  static const endpoint = 'https://mp3quran.net/api/v3/radios?language=ar';
  // A bounded JSON payload protects older, lower-memory devices against an
  // unexpectedly large API response or a misconfigured upstream proxy.
  static const int maxCatalogBytes = 2 * 1024 * 1024;
  static List<IslamicRadioStation>? _cached;

  static Future<List<IslamicRadioStation>> _decodeResponse(HttpClientResponse response) async {
    if (response.contentLength > maxCatalogBytes) {
      throw const FormatException('Radio API response exceeds 2 MB');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > maxCatalogBytes) {
        throw const FormatException('Radio API response exceeds 2 MB');
      }
      bytes.add(chunk);
    }
    // Parsing exceptions remain inside the returned Future and are shown by
    // the radio screen's retry UI rather than affecting audio/navigation.
    return parseRadioStations(jsonDecode(utf8.decode(bytes.takeBytes())));
  }

  static Future<List<IslamicRadioStation>> load({bool refresh = false}) async {
    if (!refresh && _cached != null) return _cached!;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(Uri.parse(endpoint))
          .timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) throw HttpException('Radio API ${response.statusCode}');
      final result = await _decodeResponse(response)
          .timeout(const Duration(seconds: 20));
      if (result.isEmpty) throw const FormatException('Radio list is empty');
      _cached = result;
      return result;
    } finally {
      client.close(force: true);
    }
  }
}
