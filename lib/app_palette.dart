import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'qoout_prefs.dart';

final appPalette = AppPalette();

class AppPalette extends ChangeNotifier {
  static const blueAccent = Color(0xFF346782);
  static const darkCyanSuggestion = Color(0xFF00B8B8);
  static const featureCardGold = Color(0xFFE7D3AD);

  bool dark = false;
  String light = 'green', night = 'blue';
  bool get cyan => dark && customAccent == darkCyanSuggestion;
  String get selectedAccent => dark ? night : light;
  Color? get customAccent => parseAccentHex(selectedAccent);

  // Presets and hex input share their rendered colors. customAccent still
  // describes the selection in settings, so the right option stays checked.
  Color? get _lightOverride => light == 'blue' ? blueAccent : parseAccentHex(light);

  Color? get accentOverride => dark
      ? (night == 'blue' ? blueAccent : (cyan ? null : customAccent))
      : _lightOverride;

  Color get accentColor =>
      accentOverride ?? (cyan ? const Color(0xFF00B8B8) : const Color(0xFF166A46));

  LinearGradient get featureCardGradient => LinearGradient(
        colors: prayerCardGradient,
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      );

  List<Color> get prayerCardGradient =>
      _prayerCardColors(darkMode: dark, choice: selectedAccent);

  Color get homeLogoBackground => dark ? darkHomeLogoBackground : icon;

  Color get darkHomeLogoBackground =>
      _prayerCardColors(darkMode: true, choice: night).first;

  static List<Color> _prayerCardColors({
    required bool darkMode,
    required String choice,
  }) {
    if (choice == 'green') {
      return darkMode
          ? const [Color(0xFF203B2C), Color(0xFF17291F)]
          : const [Color(0xFF3E5646), Color(0xFF156745)];
    }
    final accent =
        (choice == 'blue' ? blueAccent : parseAccentHex(choice)) ??
        const Color(0xFF166A46);
    final color = _legibleAccent(accent, onDark: false);
    return [
      Color.lerp(color, Colors.black, darkMode ? .40 : .15)!,
      Color.lerp(color, Colors.black, darkMode ? .65 : .32)!,
    ];
  }

  static Color? parseAccentHex(String input) {
    final hex = input.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(0xFF000000 | int.parse(hex, radix: 16));
  }

  static String accentHex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  Color get lightIcon =>
      _legibleAccent(_lightOverride ?? const Color(0xFF166A46), onDark: false);

  Color get icon {
    if (!dark) return lightIcon;
    final color = accentOverride;
    if (color != null) return _legibleAccent(color, onDark: true);
    return cyan ? const Color(0xFF00B8B8) : const Color(0xFF72B58E);
  }

  Color get brand {
    final color = accentOverride;
    return color == null ? accentColor : _legibleAccent(color, onDark: false);
  }

  Color get secondary => accentOverride != null
      ? Color.lerp(brand, const Color(0xFF676767), .40)!
      : cyan ? const Color(0xFF176366) : const Color(0xFF3E5646);

  // Keep the selected hue and move toward the nearest readable shade when
  // the background is very close to the chosen color.
  static Color _legibleAccent(Color color, {required bool onDark}) {
    final background = onDark ? const Color(0xFF19201C) : Colors.white;
    final target = onDark ? Colors.white : Colors.black;
    final bgLuminance = background.computeLuminance();
    double contrast(Color candidate) {
      final luminance = candidate.computeLuminance();
      return (math.max(luminance, bgLuminance) + .05) /
          (math.min(luminance, bgLuminance) + .05);
    }
    if (contrast(color) >= 4.5) return color;
    var low = 0.0;
    var high = 1.0;
    for (var step = 0; step < 9; step++) {
      final mix = (low + high) / 2;
      if (contrast(Color.lerp(color, target, mix)!) < 4.5) {
        low = mix;
      } else {
        high = mix;
      }
    }
    return Color.lerp(color, target, high)!;
  }

  Color tone(Color old) {
    final override = accentOverride;
    if (override != null && dark) {
      final tint = HSLColor.fromColor(override);
      final original = HSLColor.fromColor(old);
      final saturation = original.lightness < .25
          ? tint.saturation * .24
          : tint.saturation;
      return HSLColor.fromAHSL(
        original.alpha, tint.hue, saturation, original.lightness,
      ).toColor();
    }
    if (!cyan) return old;
    if (old == const Color(0xFF101713)) return const Color(0xFF19191B);
    final hsl = HSLColor.fromColor(old);
    if (hsl.lightness < .22) {
      return Color.lerp(
        const Color(0xFF19191B),
        const Color(0xFF00B8B8),
        hsl.lightness * .32,
      )!;
    }
    return HSLColor.fromAHSL(hsl.alpha, 180, .75, hsl.lightness).toColor();
  }

  static String _normalizeAccent(String? choice, {required bool darkMode}) {
    final color = choice == null ? null : parseAccentHex(choice);
    if (color != null) return accentHex(color);
    if (choice == 'blue' ||
        (!darkMode && choice == 'gold') ||
        (darkMode && (choice == null || choice == 'cyan'))) {
      return 'blue';
    }
    return 'green';
  }

  bool _followSystem = true;

  Future<void> load({bool? darkMode, bool followSystem = true}) async {
    final p = await QoootPrefs.instance();
    dark = darkMode ?? p.getBool('dark_mode') ?? false;
    _followSystem = followSystem;
    final savedLight = p.getString('qoout_light_accent');
    final savedDark = p.getString('qoout_dark_accent');
    light = _normalizeAccent(savedLight, darkMode: false);
    night = _normalizeAccent(savedDark, darkMode: true);
    if (savedLight == 'gold') {
      await p.setString('qoout_light_accent', light);
    }
    if (savedDark == 'cyan') {
      await p.setString('qoout_dark_accent', night);
    }
    unawaited(_syncSplash(initial: true));
  }

  Future<void> choose(String choice, {bool? darkMode}) async {
    final isDark = darkMode ?? dark;
    final value = _normalizeAccent(choice, darkMode: isDark);
    if (isDark) {
      night = value;
    } else {
      light = value;
    }
    notifyListeners();
    final p = await QoootPrefs.instance();
    await p.setString(isDark ? 'qoout_dark_accent' : 'qoout_light_accent', value);
    unawaited(_syncSplash());
  }

  void setDark(bool value, {required bool followSystem}) {
    if (dark == value && _followSystem == followSystem) return;
    final changed = dark != value;
    dark = value;
    _followSystem = followSystem;
    if (changed) notifyListeners();
    unawaited(_syncSplash());
  }

  Future<void> _syncSplash({bool initial = false}) async {
    if (!Platform.isAndroid) return;
    try {
      await const MethodChannel(
        'com.qoout/splash',
      ).invokeMethod<void>('updateSplashTheme', {
        'lightColor': lightIcon.toARGB32(),
        'darkColor': darkHomeLogoBackground.toARGB32(),
        'dark': dark,
        'initial': initial,
        'followSystem': _followSystem,
        'widgetAccent': icon.toARGB32(),
        'hadithBadgeBackground': _prayerCardColors(
          darkMode: true,
          choice: selectedAccent,
        ).first.toARGB32(),
      });
    } on MissingPluginException {
      // No Android splash bridge in widget tests.
    } on PlatformException catch (error) {
      debugPrint('Splash theme update failed: $error');
    }
  }
}
