import 'package:flutter/material.dart';
import 'qoout_prefs.dart';

final appPalette = AppPalette();

class AppPalette extends ChangeNotifier {
  bool dark = false;
  String light = 'green', night = 'green';
  bool get cyan => dark && night == 'cyan';
  Color get icon => dark
      ? (cyan ? const Color(0xFF00B8B8) : const Color(0xFF72B58E))
      : light == 'gold'
      ? const Color(0xFF846E4C)
      : const Color(0xFF166A46);
  Color get brand => cyan ? const Color(0xFF00B8B8) : const Color(0xFF166A46);
  Color get secondary =>
      cyan ? const Color(0xFF176366) : const Color(0xFF3E5646);
  Color tone(Color old) {
    if (!cyan) return old;
    if (old == const Color(0xFF101713)) return const Color(0xFF19191B);
    final hsl = HSLColor.fromColor(old);
    if (hsl.lightness < .22)
      return Color.lerp(
        const Color(0xFF19191B),
        const Color(0xFF00B8B8),
        hsl.lightness * .32,
      )!;
    return HSLColor.fromAHSL(hsl.alpha, 180, .75, hsl.lightness).toColor();
  }

  Future<void> load() async {
    final p = await QoootPrefs.instance();
    dark = p.getBool('dark_mode') ?? false;
    light = p.getString('qoout_light_accent') == 'gold' ? 'gold' : 'green';
    night = p.getString('qoout_dark_accent') == 'cyan' ? 'cyan' : 'green';
  }

  Future<void> choose(String choice) async {
    if (dark) {
      night = choice == 'cyan' ? 'cyan' : 'green';
    } else {
      light = choice == 'gold' ? 'gold' : 'green';
    }
    notifyListeners();
    final key = dark ? 'qoout_dark_accent' : 'qoout_light_accent';
    final value = dark ? night : light;
    final p = await QoootPrefs.instance();
    await p.setString(key, value);
  }

  void setDark(bool value) {
    dark = value;
    notifyListeners();
  }
}
