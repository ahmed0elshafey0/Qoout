import 'package:flutter_test/flutter_test.dart';
import 'package:dhikr_app/adhan_voice_catalog.dart';

void main() {
  test('Mahmoud Ali Elbana label keeps the existing audio resource key', () {
    final voice = AdhanVoiceCatalog.voices.firstWhere(
      (item) => item.key == 'cairo_mohamed_ali_elbana',
    );
    expect(voice.ar, 'القاهرة - محمود علي البنا');
    expect(voice.en, 'Cairo - Mahmoud Ali Elbana');
  });
}
