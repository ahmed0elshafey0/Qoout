import 'package:shared_preferences/shared_preferences.dart';

/// Single access point for the app's [SharedPreferences].
///
/// `SharedPreferences.getInstance()` already memoises its instance inside the
/// plugin, so this deliberately does NOT keep a second copy: a private cache
/// here would go stale when tests call `setMockInitialValues`, and when native
/// code (widgets/receivers) rewrites the same preferences file. Delegating
/// keeps behaviour identical while giving the project one place to change
/// preference access in the future.
class QoootPrefs {
  const QoootPrefs._();

  static Future<SharedPreferences> instance() => SharedPreferences.getInstance();
}
