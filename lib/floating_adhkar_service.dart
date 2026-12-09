import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'reminder_schedule.dart';
import 'timed_reminders.dart';
import 'reminder_collision_policy.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:timezone/timezone.dart' as tz;

import 'app_localizations.dart';
import 'notification_service.dart';
import 'qoout_prefs.dart';

/// Owns only the floating-adhkar notification queue. It deliberately reuses
/// the already-initialized notification plugin and does not touch adhan code.
class FloatingAdhkarService {
  FloatingAdhkarService._();

  static const boolKey = 'notify_floating_adhkar_enabled';
  static const spokenKey = 'notify_floating_adhkar_spoken';
  static const intervalKey = 'notify_floating_adhkar_interval_minutes';
  static const idsKey = 'notify_floating_adhkar_scheduled_ids';
  static const _idBase = 1090000;
  static const _scheduleSchema = 4;

  static const _adhkar = <({String ar, String en, String sound})>[
    (
      ar: 'سبحان الله',
      en: 'Subhan Allah',
      sound: 'azkar_subhanallah',
    ),
    (
      ar: 'الحمد لله',
      en: 'Alhamdulillah',
      sound: 'azkar_alhamdulillah',
    ),
    (
      ar: 'الله أكبر',
      en: 'Allahu Akbar',
      sound: 'azkar_allahu_akbar',
    ),
    (
      ar: 'لا إله إلا الله',
      en: 'La ilaha illa Allah',
      sound: 'azkar_tahlil',
    ),
    (
      ar: 'أستغفر الله',
      en: 'Astaghfirullah',
      sound: 'azkar_istighfar',
    ),
    (
      ar: 'سبحان الله وبحمده',
      en: 'Subhan Allah wa bihamdih',
      sound: 'azkar_tasbih_praise',
    ),
    (
      ar: 'سبحان الله العظيم',
      en: 'Subhan Allah Al-Azeem',
      sound: 'azkar_tasbih_azeem',
    ),
    (
      ar: 'اللهم صل وسلم على نبينا محمد',
      en: 'Allahumma salli wa sallim ala Nabiyyina Muhammad',
      sound: 'azkar_salawat',
    ),
    (
      ar: 'رضيت بالله ربًا، وبالإسلام دينًا، وبمحمد ﷺ نبيًا',
      en: 'I am pleased with Allah as Lord, Islam as religion and Muhammad ﷺ as Prophet',
      sound: 'azkar_raditu',
    ),
    (
      ar: 'سبحان الله وبحمده، سبحان الله العظيم',
      en: 'Glory and praise be to Allah; Glory be to Allah the Great',
      sound: 'azkar_tasbih_both',
    ),
    (
      ar: 'اللهم أعني على ذكرك وشكرك وحسن عبادتك',
      en: 'O Allah, help me remember You, thank You and worship You well',
      sound: 'azkar_help_me_worship',
    ),
  ];

  /// Rebuilds a small rolling queue inside both the feature's own daily
  /// window and the app-wide notification window at the top of Notifications.
  /// The small cap is intentional: all Qoout reminders share Android's per-app
  /// AlarmManager allowance with prayer and adhan schedules.
  static Future<void> rescheduleIfNeeded() =>
      DhikrNotifications.instance.serializeExternalSchedule(() async {
        final prefs = await QoootPrefs.instance();
        final due = prefs.getInt('floating_refresh_due_ms') ?? 0;
        final schema = prefs.getInt('floating_schedule_schema_v2') ?? 0;
        // Explicit settings changes call reschedule(); this is periodic only.
        final timezone =
            '${tz.local.name}:${DateTime.now().timeZoneOffset.inMinutes}';
        if (schema == _scheduleSchema &&
            due > DateTime.now().millisecondsSinceEpoch &&
            prefs.getString('floating_refresh_timezone') == timezone) {
          return;
        }
        await rebuildUnderLease();
      });

  static Future<void> reschedule() =>
      DhikrNotifications.instance.serializeExternalSchedule(rebuildUnderLease);

  static Future<void> rebuildUnderLease() async {
    await DhikrNotifications.instance.initialize();
    final prefs = await QoootPrefs.instance();
    await prefs.remove('floating_refresh_due_ms');
    final plugin = DhikrNotifications.instance.plugin;
    final previousIds = (Platform.isAndroid ? const <String>[] : prefs.getStringList(idsKey) ?? const <String>[])
        .map((value) => int.tryParse(value))
        .whereType<int>()
        .toSet();
    for (final id in previousIds) {
      try {
        await plugin.cancel(id);
      } catch (error) {
        // A stale alarm ID must not prevent the next reminders from being set.
        debugPrint(
          'Qoout floating adhkar: could not cancel old alarm $id: $error',
        );
      }
    }
    await prefs.setStringList(idsKey, const <String>[]);

    if (!(prefs.getBool(boolKey) ?? false)) {
      await TimedReminders.replace('floating', []);
      await _recordRefresh();
      return;
    }

    // Keep the user's selected interval unchanged in settings; only Android's
    // actual schedule runs one minute later (20 -> 21, 30 -> 31, etc.).
    final chosenInterval = (prefs.getInt(intervalKey) ?? 60).clamp(20, 1440).toInt();
    final interval = effectiveGeneralDhikrIntervalMinutes(chosenInterval);
    final sharedStart =
        (prefs.getInt('notify_window_start_hour') ?? prefs.getInt('notify_salawat_start_hour') ?? 7) * 60 +
        (prefs.getInt('notify_window_start_minute') ?? prefs.getInt('notify_salawat_start_minute') ?? 0);
    final sharedEnd =
        (prefs.getInt('notify_window_end_hour') ?? prefs.getInt('notify_salawat_end_hour') ?? 21) * 60 +
        (prefs.getInt('notify_window_end_minute') ?? prefs.getInt('notify_salawat_end_minute') ?? 0);

    if (sharedStart == sharedEnd) {
      // Preserve the existing zero-length general-adhkar window.
      await TimedReminders.replace('floating', []);
      await _recordRefresh();
      return;
    }
    final now = tz.TZDateTime.now(tz.local);
    // Shared native prayer-quiet windows also apply to floating adhkar.
    final quiet = <(int, int)>[];
    try {
      final stored = jsonDecode(prefs.getString('notify_prayer_quiet_windows_v1') ?? '[]') as List<dynamic>;
      for (final item in stored) {
        if (item is List && item.length == 2 && item[0] is num && item[1] is num) {
          quiet.add(((item[0] as num).toInt(), (item[1] as num).toInt()));
        }
      }
    } catch (_) { /* No location data yet: do not guess prayer times. */ }
    final events = <({int id, tz.TZDateTime when, int dhikrIndex})>[];
    final horizon = now.add(Duration(days: Platform.isAndroid ? 14 : 1));
    final dailyOrder = <int, List<int>>{};
    for (final occurrence in buildReminderOccurrences(
      now: Platform.isAndroid ? now.subtract(const Duration(minutes: 20)) : now, until: horizon, firstMinute: sharedStart, intervalMinutes: interval,
      windowStartMinute: sharedStart, windowEndMinute: sharedEnd,
      budget: 1200, includeWindowEnd: false,
    )) {
      final when = occurrence.when;
      final at = when.millisecondsSinceEpoch;
      if (quiet.any((window) => at >= window.$1 && at < window.$2)) continue;
      final id = reminderMinuteId(_idBase, when);
      final elapsed = (when.hour * 60 + when.minute - sharedStart) % 1440;
      final day = DateTime.utc(when.year, when.month, when.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
      final order = dailyOrder.putIfAbsent(day, () =>
          List<int>.generate(_adhkar.length, (i) => i)..shuffle(Random(day)));
      final index = order[(elapsed ~/ interval) % order.length];
      events.add((id: id, when: when, dhikrIndex: index));
    }

    final plannedIds = events
        .map((event) => event.id.toString())
        .toList(growable: false);
    // The Android journal owns native IDs; the plugin needs its own list elsewhere.
    if (!Platform.isAndroid) await prefs.setStringList(idsKey, plannedIds);
    if (Platform.isAndroid) {
      await TimedReminders.replace('floating', [
        for (final event in events)
          TimedReminders.event(
            id: event.id,
            when: event.when,
            title: isEnglish
                ? 'Qoout · A moment of remembrance'
                : 'قُوت · لحظة ذِكر',
            body: isEnglish
                ? _adhkar[event.dhikrIndex].en
                : _adhkar[event.dhikrIndex].ar,
            soundAsset: _adhkar[event.dhikrIndex].sound,
            channelId: 'qoout_floating_adhkar_v3',
            channelName: 'الأذكار العائمة في قُوت',
            // Doze can hold an alarm for ~9 minutes; 10 minutes silently dropped late
            // reminders. Allow up to two intervals (5-20 minutes) before expiry.
            maxDelay: Duration(minutes: (interval * 2).clamp(5, 20)),
          ),
      ]);
      await _recordRefresh();
      return;
    }
    final scheduledIds = <String>[];
    for (final event in events) {
      final dhikr = _adhkar[event.dhikrIndex];
      final title = isEnglish
          ? 'Qoout · A moment of remembrance'
          : 'قُوت · لحظة ذِكر';
      final body = isEnglish ? dhikr.en : dhikr.ar;
      try {
        await plugin.zonedSchedule(
          event.id,
          title,
          body,
          event.when,
          NotificationDetails(
            android: AndroidNotificationDetails(
              // v3 is a fresh HIGH-importance channel. Android preserves the
              // importance of existing channels, so the older v2 DEFAULT channel
              // cannot be upgraded programmatically after it has been created.
              'qoout_floating_adhkar_v3',
              isEnglish ? 'Qoout floating adhkar' : 'الأذكار العائمة في قُوت',
              channelDescription: isEnglish
                  ? 'High-importance, readable short remembrance notifications.'
                  : 'إشعارات أذكار قصيرة واضحة وبارزة من قُوت.',
              timeoutAfter: 5 * 60 * 1000,
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.reminder,
              visibility: NotificationVisibility.public,
              ticker: '$title: $body',
              icon: '@drawable/ic_stat_qoout',
              playSound: true,
              styleInformation: BigTextStyleInformation(
                body,
                contentTitle: title,
                summaryText: isEnglish
                    ? 'Qoout · A moment of remembrance'
                    : 'قُوت · لحظة ذِكر',
              ),
            ),
            iOS: const DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        scheduledIds.add(event.id.toString());
      } on PlatformException catch (error) {
        // Android limits the number of alarms owned by one app (the rest of
        // Qoout already uses a rolling queue for prayer and regular reminders).
        // Stop cleanly instead of surfacing the platform stack trace to users.
        debugPrint(
          'Qoout floating adhkar scheduling stopped at alarm limit: ${error.code} ${error.message}',
        );
        break;
      } catch (error) {
        debugPrint('Qoout floating adhkar scheduling failed: $error');
        break;
      }
    }

    await prefs.setStringList(idsKey, scheduledIds);
    if (scheduledIds.length == events.length) {
      await _recordRefresh();
    }
  }

  static Future<void> _recordRefresh() async {
    final prefs = await QoootPrefs.instance();
    final due = DateTime.now().add(Duration(hours: Platform.isAndroid ? 48 : 12));
    await prefs.setInt('floating_refresh_due_ms', due.millisecondsSinceEpoch);
    await prefs.setInt('floating_schedule_schema_v2', _scheduleSchema);
    await prefs.setString(
      'floating_refresh_timezone',
      '${tz.local.name}:${DateTime.now().timeZoneOffset.inMinutes}',
    );
  }
}
