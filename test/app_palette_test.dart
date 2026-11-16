import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lib/app_palette.dart';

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
      await p.choose('gold');
      expect(p.icon, const Color(0xFF846E4C));
      p.setDark(true);
      expect(p.night, 'green');
      await p.choose('cyan');
      expect(p.tone(const Color(0xFF101713)), const Color(0xFF19191B));
      expect(p.tone(old), isNot(old));
      final restored = AppPalette();
      await restored.load();
      expect(restored.light, 'gold');
      expect(restored.night, 'cyan');
      restored.setDark(false);
      expect(restored.icon, const Color(0xFF846E4C));
      restored.setDark(true);
      expect(restored.icon, const Color(0xFF00B8B8));
      await restored.choose('green');
      expect(restored.tone(old), old);
      p.dispose();
      restored.dispose();
    },
  );
}
