import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('prayer approach, iqama and remembrance default on for a new install', () async {
    SharedPreferences.setMockInitialValues({});
    await DhikrNotifications.instance.ensureFirstRunDefaults();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notify_approach_enabled'), isTrue);
    expect(prefs.getBool('notify_iqama_enabled'), isTrue);
    expect(prefs.getBool('notify_pre_prayer_hadith_enabled'), isTrue);
    expect(prefs.getBool('notify_floating_adhkar_enabled'), isTrue);
  });

  test('an existing explicit off selection is not overridden', () async {
    SharedPreferences.setMockInitialValues({
      'qoout_first_run_defaults_applied': true,
      'notify_approach_enabled': false,
      'notify_iqama_enabled': false,
      'notify_pre_prayer_hadith_enabled': false,
      'notify_floating_adhkar_enabled': false,
    });
    await DhikrNotifications.instance.ensureFirstRunDefaults();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notify_approach_enabled'), isFalse);
    expect(prefs.getBool('notify_iqama_enabled'), isFalse);
    expect(prefs.getBool('notify_pre_prayer_hadith_enabled'), isFalse);
    expect(prefs.getBool('notify_floating_adhkar_enabled'), isFalse);
  });

  test('missing defaults migrate on existing installation without resetting other preferences', () async {
    SharedPreferences.setMockInitialValues({
      'qoout_first_run_defaults_applied': true,
      'notify_morning_enabled': false,
    });
    await DhikrNotifications.instance.ensureFirstRunDefaults();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notify_approach_enabled'), isTrue);
    expect(prefs.getBool('notify_iqama_enabled'), isTrue);
    expect(prefs.getBool('notify_morning_enabled'), isFalse);
  });
}
