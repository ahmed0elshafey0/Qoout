import 'dart:math';
import 'dart:io';
import 'timed_reminders.dart';
import 'notification_policy.dart';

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
  static const intervalKey = 'notify_floating_adhkar_interval_minutes';
  static const idsKey = 'notify_floating_adhkar_scheduled_ids';
  static const _idBase = 170000;
  static const _queueLimit = 12;

  static const _adhkar = <({String ar, String en})>[
    (ar: 'سبحان الله', en: 'Subhan Allah'),
    (ar: 'الحمد لله', en: 'Alhamdulillah'),
    (ar: 'الله أكبر', en: 'Allahu Akbar'),
    (ar: 'لا إله إلا الله', en: 'La ilaha illa Allah'),
    (ar: 'أستغفر الله', en: 'Astaghfirullah'),
    (ar: 'سبحان الله وبحمده', en: 'Subhan Allah wa bihamdih'),
    (ar: 'سبحان الله العظيم', en: 'Subhan Allah Al-Azeem'),
    (ar: 'لا حول ولا قوة إلا بالله', en: 'La hawla wa la quwwata illa billah'),
    (
      ar: 'اللهم صل وسلم على نبينا محمد',
      en: 'Allahumma salli wa sallim ala Nabiyyina Muhammad',
    ),
    (
      ar: 'رضيت بالله ربًا، وبالإسلام دينًا، وبمحمد ﷺ نبيًا',
      en: 'I am pleased with Allah as Lord, Islam as religion and Muhammad ﷺ as Prophet',
    ),
    (ar: 'حسبي الله ونعم الوكيل', en: 'Hasbiyallahu wa ni’mal wakeel'),
    (
      ar: 'يا حي يا قيوم برحمتك أستغيث',
      en: 'Ya Hayyu Ya Qayyum, by Your mercy I seek help',
    ),
    (ar: 'اللهم اغفر لي', en: 'Allahummaghfir li'),
    (ar: 'رب اغفر لي وتب عليّ', en: 'Rabbi ighfir li wa tub alayya'),
    (
      ar: 'سبحان الله وبحمده، سبحان الله العظيم',
      en: 'Glory and praise be to Allah; Glory be to Allah the Great',
    ),
    (
      ar: 'اللهم أعني على ذكرك وشكرك وحسن عبادتك',
      en: 'O Allah, help me remember You, thank You and worship You well',
    ),
  ];

  /// Rebuilds a small rolling queue inside both the feature's own daily
  /// window and the app-wide notification window at the top of Notifications.
  /// The small cap is intentional: all Qoout reminders share Android's per-app
  /// AlarmManager allowance with prayer and adhan schedules.
  static Future<void>
  rescheduleIfNeeded() => DhikrNotifications.instance.serializeExternalSchedule(
    () async {
      final prefs = await QoootPrefs.instance();
      final due = prefs.getInt('floating_refresh_due_ms') ?? 0;
      // Explicit settings changes call reschedule(); this is only periodic work.
      final timezone =
          '${tz.local.name}:${DateTime.now().timeZoneOffset.inMinutes}';
      if (due > DateTime.now().millisecondsSinceEpoch &&
          prefs.getString('floating_refresh_timezone') == timezone)
        return;
      await _reschedule();
    },
  );

  static Future<void> reschedule() =>
      DhikrNotifications.instance.serializeExternalSchedule(_reschedule);

  static Future<void> _reschedule() async {
    await DhikrNotifications.instance.initialize();
    final prefs = await QoootPrefs.instance();
    await prefs.remove('floating_refresh_due_ms');
    final plugin = DhikrNotifications.instance.plugin;
    final previousIds = (prefs.getStringList(idsKey) ?? const <String>[])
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
      return;
    }

    final interval = (prefs.getInt(intervalKey) ?? 60).clamp(10, 1440).toInt();
    final sharedStart =
        (prefs.getInt('notify_window_start_hour') ?? 6) * 60 +
        (prefs.getInt('notify_window_start_minute') ?? 0);
    final sharedEnd =
        (prefs.getInt('notify_window_end_hour') ?? 23) * 60 +
        (prefs.getInt('notify_window_end_minute') ?? 0);

    final now = tz.TZDateTime.now(tz.local);
    final events = <({int id, tz.TZDateTime when, int dhikrIndex})>[];
    final random = Random();
    var previousIndex = prefs.getInt('notify_floating_adhkar_last_index') ?? -1;

    // Floating adhkar use the exact same daily window configured at the
    // top of the Notifications page; there is no second start/end setting.
    if (sharedStart == sharedEnd) {
      await TimedReminders.replace('floating', []);
      return;
    }
    final crossesMidnight = sharedEnd < sharedStart;
    final firstDayOffset = crossesMidnight ? -1 : 0;
    final localToday = tz.TZDateTime(tz.local, now.year, now.month, now.day);
    for (
      var day = firstDayOffset;
      day < 300 && events.length < _queueLimit;
      day++
    ) {
      final date = reminderCivilDay(localToday, day, hour: 0, minute: 0);
      final windowStart = reminderCivilDay(
        date,
        0,
        hour: sharedStart ~/ 60,
        minute: sharedStart % 60,
      );
      final windowEnd = reminderCivilDay(
        date,
        crossesMidnight ? 1 : 0,
        hour: sharedEnd ~/ 60,
        minute: sharedEnd % 60,
      );

      for (
        var when = windowStart;
        when.isBefore(windowEnd) && events.length < _queueLimit;
        when = when.add(Duration(minutes: interval))
      ) {
        if (!when.isAfter(now)) continue;

        var index = random.nextInt(_adhkar.length);
        if (index == previousIndex) index = (index + 1) % _adhkar.length;
        events.add((
          id: _idBase + events.length,
          when: when,
          dhikrIndex: index,
        ));
        previousIndex = index;
      }
    }

    final plannedIds = events
        .map((event) => event.id.toString())
        .toList(growable: false);
    // Persist ownership before scheduling, so a partial process interruption
    // can still clean up every ID on the next app start.
    await prefs.setStringList(idsKey, plannedIds);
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
            channelId: 'qoout_floating_adhkar_v3',
            channelName: 'الأذكار العائمة في قُوت',
            maxDelay: Duration(minutes: interval.clamp(1, 10)),
          ),
      ]);
      await prefs.setInt('notify_floating_adhkar_last_index', previousIndex);
      await _recordRefresh(events.isEmpty ? null : events.last.when);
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
              timeoutAfter: 20 * 60 * 1000,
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
    await prefs.setInt('notify_floating_adhkar_last_index', previousIndex);
    if (scheduledIds.length == events.length) {
      await _recordRefresh(events.isEmpty ? null : events.last.when);
    }
  }

  static Future<void> _recordRefresh(DateTime? last) async {
    final prefs = await QoootPrefs.instance();
    final due =
        last?.subtract(const Duration(hours: 1)) ??
        DateTime.now().add(const Duration(hours: 6));
    await prefs.setInt('floating_refresh_due_ms', due.millisecondsSinceEpoch);
    await prefs.setString(
      'floating_refresh_timezone',
      '${tz.local.name}:${DateTime.now().timeZoneOffset.inMinutes}',
    );
  }
}
