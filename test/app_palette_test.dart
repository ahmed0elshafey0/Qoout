import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qoout/app_palette.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'light and dark selections persist independently and keep old defaults',
    () async {
      SharedPreferences.setMockInitialValues({});
      final p = AppPalette();
      await p.load();
      expect(p.icon, const Color(0xFF166A46));
      expect(p.brand, const Color(0xFF166A46));
      final old = p.tone(const Color(0xFF26372E));
      await p.choose('blue');
      expect(p.icon, const Color(0xFF346782));
      p.setDark(true);
      expect(p.night, 'blue');
      expect(p.accentColor, AppPalette.blueAccent);
      expect(p.brand, AppPalette.blueAccent);
      await p.choose('#00B8B8');
      expect(p.tone(const Color(0xFF101713)), const Color(0xFF19191B));
      expect(p.tone(old), isNot(old));
      final restored = AppPalette();
      await restored.load();
      expect(restored.light, 'blue');
      expect(restored.night, '#00B8B8');
      restored.setDark(false);
      expect(restored.icon, const Color(0xFF346782));
      restored.setDark(true);
      expect(restored.icon, const Color(0xFF00B8B8));
      await restored.choose('green');
      expect(restored.tone(old), old);
      p.dispose();
      restored.dispose();
    },
  );

  test('migrates old light gold and dark cyan presets to blue', () async {
    SharedPreferences.setMockInitialValues({
      'qoout_light_accent': 'gold',
      'qoout_dark_accent': 'cyan',
    });
    final palette = AppPalette();
    await palette.load(darkMode: true);
    expect(palette.night, 'blue');
    expect(palette.light, 'blue');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('qoout_light_accent'), 'blue');
    expect(prefs.getString('qoout_dark_accent'), 'blue');
    palette.setDark(false);
    expect(palette.icon, const Color(0xFF346782));
    palette.dispose();
  });

  test('blue preset and identical hex share all rendered palette values', () async {
    SharedPreferences.setMockInitialValues({});
    final palette = AppPalette();
    await palette.load();
    await palette.choose('blue');
    final preset = [
      palette.icon,
      palette.brand,
      palette.secondary,
      palette.accentColor,
      ...palette.prayerCardGradient,
    ];
    expect(palette.brand, AppPalette.blueAccent);
    expect(palette.secondary, isNot(const Color(0xFF3E5646)));
    expect(palette.customAccent, isNull);

    await palette.choose('#346782');
    expect(palette.customAccent, AppPalette.blueAccent);
    expect([
      palette.icon,
      palette.brand,
      palette.secondary,
      palette.accentColor,
      ...palette.prayerCardGradient,
    ], preset);
    palette.dispose();
  });

  test('custom accent survives reload for each appearance', () async {
    SharedPreferences.setMockInitialValues({});
    final palette = AppPalette();
    await palette.load();
    await palette.choose(' #b15073 ', darkMode: false);
    await palette.choose('#2f7da8', darkMode: true);
    expect(palette.selectedAccent, '#B15073');
    expect(palette.customAccent, const Color(0xFFB15073));
    expect(AppPalette.parseAccentHex('#1234'), isNull);

    final restored = AppPalette();
    await restored.load(darkMode: true);
    expect(restored.selectedAccent, '#2F7DA8');
    await restored.choose('#00B8B8');
    restored.setDark(false);
    expect(restored.selectedAccent, '#B15073');
    restored.setDark(true);
    expect(restored.selectedAccent, '#00B8B8');
    palette.dispose();
    restored.dispose();
  });
}
