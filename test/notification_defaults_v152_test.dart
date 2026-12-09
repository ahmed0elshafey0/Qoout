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

  test('new reminder times replace old saved times exactly once', () async {
    SharedPreferences.setMockInitialValues({
      'notify_window_start_hour': 6,
      'notify_window_start_minute': 15,
      'notify_window_end_hour': 23,
      'notify_morning_minute': 45,
      'notify_friday_kahf_minute': 0,
      'notify_morning_enabled': false,
      'notify_salawat_interval_minutes': 45,
      'notify_floating_adhkar_interval_minutes': 20,
    });
    final scheduler = DhikrNotifications.instance;
    await scheduler.migrateReminderTimes();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('notify_window_start_hour'), 7);
    expect(prefs.getInt('notify_window_start_minute'), 0);
    expect(prefs.getInt('notify_window_end_hour'), 21);
    expect(prefs.getInt('notify_window_end_minute'), 0);
    expect(prefs.getInt('notify_morning_hour'), 7);
    expect(prefs.getInt('notify_morning_minute'), 30);
    expect(prefs.getInt('notify_friday_kahf_hour'), 9);
    expect(prefs.getInt('notify_friday_kahf_minute'), 30);
    expect(prefs.getBool('notify_morning_enabled'), isFalse);
    expect(prefs.getInt('notify_salawat_interval_minutes'), 45);
    expect(prefs.getInt('notify_floating_adhkar_interval_minutes'), 20);
    await prefs.setInt('notify_morning_minute', 40);
    await scheduler.migrateReminderTimes();
    expect(prefs.getInt('notify_morning_minute'), 40);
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
