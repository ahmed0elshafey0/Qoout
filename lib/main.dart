import 'post_adhan_notification_policy.dart';
import 'widgets/clean_switch_theme.dart';
import 'spoken_reminders_page.dart';
import 'widgets/share_apk_button.dart';
import 'quran/audio/audio_engine.dart';
import 'library/islamic_library.dart';
import 'utils/calendar_day.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show DartPluginRegistrant;
import 'data/daily_hadiths.dart';
import 'data/hadith_explanations.dart';
import 'daily_hadith_provider.dart';
import 'pages/asma_ul_husna_page.dart';
import 'pages/calendar_page.dart';
import 'dua_library.dart';
import 'notification_service.dart';
import 'app_localizations.dart';
import 'app_ticker.dart';
import 'app_palette.dart';
import 'widgets/dhikr_counter.dart';
import 'widgets/dhikr_reader_layout.dart';
import 'azan_settings_page.dart';
import 'prayer_offsets_page.dart';
import 'prayer_time_adjustments.dart';
import 'floating_adhkar_service.dart';
import 'pages/zakat_calculator_page.dart';
import 'pages/feedback_page.dart';
import 'pages/quran_home_page.dart';
import 'pages/tasabih_page.dart';
import 'brand_avatar.dart';
import 'background_reliability.dart';
import 'widgets/settings_permission_card.dart';
import 'fast_page_route.dart';
import 'update_center_page.dart';
import 'update_service.dart';
import 'home_widget_service.dart';
import 'home_layout_preferences.dart';
import 'home_ascii_digits.dart';
import 'qoout_svg_icons.dart';
import 'radio/radio_page.dart';
import 'widgets/qoout_floating_audio_bar.dart';
import 'location_access.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'qoout_numerals.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:adhan/adhan.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hijri/hijri_calendar.dart';
import 'qoout_prefs.dart';

// The app's screens live in lib/main_parts/ as `part` files of this library.
// They share main.dart's imports and private (_) names, so no declaration
// was renamed or changed when main.dart was split.
part 'main_parts/app_shell.dart';
part 'main_parts/onboarding_pages.dart';
part 'main_parts/home_page.dart';
part 'main_parts/daily_hadith_card.dart';
part 'main_parts/home_widgets.dart';
part 'main_parts/dhikr_catalog.dart';
part 'main_parts/dhikr_navigation.dart';
part 'main_parts/guided_tasbih_page.dart';
part 'main_parts/dhikr_list_page.dart';
part 'main_parts/qibla_page.dart';
part 'main_parts/prayer_page.dart';
part 'main_parts/manual_location.dart';
part 'main_parts/more_settings_pages.dart';
part 'main_parts/notification_location_pages.dart';

const _followSystemAppearanceKey = 'qoout_follow_system_appearance';
bool onboardingDone = false;
final ValueNotifier<bool> _followSystemAppearance = ValueNotifier<bool>(true);
bool _manualDarkMode = false;

bool get _systemIsDark =>
    WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;

void _applyAppAppearance() {
  final dark = _followSystemAppearance.value ? _systemIsDark : _manualDarkMode;
  appPalette.setDark(dark, followSystem: _followSystemAppearance.value);
  appDarkMode.value = dark;
}

Future<void> _setFollowSystemAppearance(bool enabled) async {
  _followSystemAppearance.value = enabled;
  _applyAppAppearance();
  await (await QoootPrefs.instance()).setBool(_followSystemAppearanceKey, enabled);
}

Future<void> _setManualAppAppearance(bool dark) async {
  _manualDarkMode = dark;
  _applyAppAppearance();
  await (await QoootPrefs.instance()).setBool('dark_mode', dark);
}

final ValueNotifier<bool> appDarkMode = ValueNotifier<bool>(false);
final ValueNotifier<double> appFontScale = ValueNotifier<double>(1.0);
// Cairo is the app default; a user-selected font is restored from preferences.
final ValueNotifier<String> appFontFamily = ValueNotifier<String>('Cairo');
final ValueNotifier<bool> appHapticsEnabled = ValueNotifier<bool>(true);
const MethodChannel _qooutHapticsChannel = MethodChannel('com.qoout/haptics');
const MethodChannel _qooutNotificationNavigationChannel =
    MethodChannel('com.qoout/notification_navigation');
final GlobalKey<_MainShellState> _mainShellKey = GlobalKey<_MainShellState>();

/// Sends a short ordinary vibration through Android's native vibrator service.
Future<bool> _sendQooutHaptic(String event) async {
  if (!appHapticsEnabled.value) return false;

  try {
    return await _qooutHapticsChannel.invokeMethod<bool>(
          'pulse',
          {'event': event},
        ) ??
        false;
  } on MissingPluginException {
    debugPrint('Qoout native vibrator channel is not registered.');
    return false;
  } on PlatformException catch (error) {
    debugPrint('Qoout native vibration failed: ${error.code} ${error.message}');
    return false;
  } catch (error) {
    debugPrint('Qoout native vibration unexpected error: $error');
    return false;
  }
}

Future<void> _qooutHaptic(String event) async {
  if (!appHapticsEnabled.value) return;
  await _sendQooutHaptic(event);
}
final ValueNotifier<int> appDailyDhikrCount = ValueNotifier<int>(0);
final ValueNotifier<({double latitude, double longitude})?> appPrayerCoordinates =
    ValueNotifier<({double latitude, double longitude})?>(null);

bool _backgroundServicesStarted = false;

@pragma('vm:entry-point')
Future<void> notificationSchedulerMain() async {
  // The background engine is created by ScheduleRefreshService with manual
  // native plugin registration; Dart-side plugin implementations (for example
  // shared_preferences) must be registered explicitly in this entry point.
  WidgetsFlutterBinding.ensureInitialized();
  var success = false;
  String? failure;
  try {
    DartPluginRegistrant.ensureInitialized();
    final prefs = await QoootPrefs.instance();
    await prefs.reload();
    appLanguage.value = prefs.getString('app_language') ?? 'ar';
    // A background FlutterEngine has its own static notifiers. Without this,
    // automatic renewal silently loses the saved global prayer-time correction.
    await PrayerTimeAdjustments.load(prefs);
    await DhikrNotifications.instance.rescheduleSavedSettingsIfNeeded();
    await FloatingAdhkarService.rescheduleIfNeeded();
    success = true;
  } catch (error, stack) {
    failure = error.toString();
    debugPrint('Background schedule refresh failed: $error\n$stack');
  } finally {
    await const MethodChannel('com.qoout/schedule_refresh').invokeMethod<void>('finished', {'success': success, 'error': failure});
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await QoootPrefs.instance();
  try {
    await QooutUpdateService.cleanupAfterInstallerReturn();
  } catch (error) {
    debugPrint('Qoout updater startup cleanup skipped: $error');
  }
  appLanguage.value = prefs.getString('app_language') ?? 'ar';
  onboardingDone = prefs.getBool('qoout_onboarding_done') ?? false;
  // One-time cleanup of legacy profile data. Avoid issuing two platform
  // writes on every cold start after those keys have already been removed.
  if (prefs.containsKey('qoout_profile_name') ||
      prefs.containsKey('qoout_profile_image_path')) {
    await prefs.remove('qoout_profile_name');
    await prefs.remove('qoout_profile_image_path');
  }
  _followSystemAppearance.value = prefs.getBool(_followSystemAppearanceKey) ?? true;
  _manualDarkMode = prefs.getBool('dark_mode') ?? false;
  final effectiveDark = _followSystemAppearance.value ? _systemIsDark : _manualDarkMode;
  await appPalette.load(
    darkMode: effectiveDark,
    followSystem: _followSystemAppearance.value,
  );
  appDarkMode.value = effectiveDark;
  appHapticsEnabled.value = prefs.getBool('qoout_haptics_enabled') ?? true;
  appFontScale.value = prefs.getDouble('font_scale') ?? 1.0;
  qooutIndicNumerals.value = prefs.getBool(qooutIndicNumeralsKey) ?? false;
  const supportedFontFamilies = {
    'Roboto', 'TS Hiba', 'Amiri', 'NotoNaskhArabic', 'Tajawal', 'Cairo',
    'IBMPlexSansArabic', 'ReadexPro', 'Alexandria', 'Almarai', 'ElMessiri',
  };
  final savedFontFamily = prefs.getString('app_font_family') ?? 'Cairo';
  appFontFamily.value = supportedFontFamilies.contains(savedFontFamily) ? savedFontFamily : 'Cairo';
  appDailyDhikrCount.value = prefs.getInt(_dailyDhikrKey(DateTime.now())) ?? 0;
  await PrayerTimeAdjustments.load(prefs);
  final latitude = prefs.getDouble('prayer_latitude');
  final longitude = prefs.getDouble('prayer_longitude');
  if (latitude != null && longitude != null) {
    appPrayerCoordinates.value = (latitude: latitude, longitude: longitude);
  }

  // Do not wait for notification plugin initialization or for hundreds of
  // pending alarms before showing the first screen.
  runApp(const DhikrApp());
  // When the user opts in, check the update manifest at startup and let
  // Android DownloadManager handle any APK transfer independently of Flutter UI.
  unawaited(QooutUpdateService.autoCheckAndDownloadIfEnabled());
}

Color get green => appPalette.brand;
Color get darkGreen => appPalette.secondary;
const pageBg = Color(0xFFF9FAFB);
const gold = Color(0xFF846D4A);
const ink = Color(0xFF202923);
const muted = Color(0xFF7C877F);

/// geocoding 4.x applies locale through setLocaleIdentifier(), not through a
/// named argument on placemarkFromCoordinates(). Keep the two operations in
/// one helper so all location labels follow the app language consistently.
Future<List<Placemark>> _placemarksInAppLanguage(
  double latitude,
  double longitude,
) async {
  final localeIdentifier = isEnglish ? 'en_US' : 'ar_EG';
  await setLocaleIdentifier(localeIdentifier);
  return placemarkFromCoordinates(latitude, longitude);
}
