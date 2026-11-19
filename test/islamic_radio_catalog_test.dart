import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/radio/radio_catalog.dart';

void main() {
  test('MP3Quran v3 radios are parsed and deduplicated', () {
    final stations = parseRadioStations({
      'radios': [
        {'id': 10, 'name': 'إذاعة القرآن الكريم', 'url': 'https://Qurango.net/radio/quran'},
        {'id': 10, 'name': 'duplicated', 'url': 'https://Qurango.net/radio/quran'},
        {'id': 20, 'name': 'Test', 'url': 'https://example.com/live'},
      ],
    });
    expect(stations.length, 2);
    expect(stations.first.name, 'إذاعة القرآن الكريم');
    expect(stations.first.id, 10);
  });

  test('invalid or insecure stream URLs are skipped', () {
    expect(parseRadioStations({'radios': [
      {'id': 1, 'name': 'Unsafe', 'url': 'http://example.com/radio'},
      {'id': 2, 'name': 'Empty', 'url': ''},
      {'id': 3, 'name': 'Valid', 'url': 'https://example.org/radio'},
    ]}).length, 1);
  });

  test('malformed response reports failure instead of fake stations', () {
    expect(() => parseRadioStations({'channels': []}), throwsFormatException);
  });
  test('live section contains all stations; topical sections are disjoint', () {
    final stations = parseRadioStations({
      'radios': [
        {'id': 1, 'name': 'إذاعة القرآن الكريم', 'url': 'https://example.com/1'},
        {'id': 2, 'name': 'إذاعة الشيخ عبدالباسط عبدالصمد', 'url': 'https://example.com/2'},
        {'id': 3, 'name': 'إذاعة تفسير القرآن الكريم', 'url': 'https://example.com/3'},
        {'id': 4, 'name': 'تلاوات خاشعة', 'url': 'https://example.com/4'},
      ],
    });
    expect(stationsInRadioCategory(stations, RadioCategory.live).length, 4);
    expect(stationsInRadioCategory(stations, RadioCategory.quran).map((s) => s.id), [1, 4]);
    expect(stationsInRadioCategory(stations, RadioCategory.readers).map((s) => s.id), [2]);
    expect(stationsInRadioCategory(stations, RadioCategory.knowledge).map((s) => s.id), [3]);
    expect(RadioCategory.values.first, RadioCategory.live);
  });

  test('a radio can be reused by the mini player without losing its URL', () {
    final station = parseRadioStations({'radios': [
      {'id': 41, 'name': 'اختبار', 'url': 'https://example.org/stream'},
    ]}).single;
    expect(station.url, 'https://example.org/stream');
  });
}

// Categories are Qoout UI groupings, not fields claimed to be provided by API.
