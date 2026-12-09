import 'utils/calendar_day.dart';
import 'dart:io';
import 'dart:convert';
import 'timed_reminders.dart';
import 'floating_adhkar_service.dart';
import 'post_adhan_notification_policy.dart';
import 'notification_policy.dart';

import 'package:flutter/services.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:adhan/adhan.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'prayer_time_adjustments.dart';
import 'adhan_audio_service.dart';
import 'adhan_voice_catalog.dart';
import 'qoout_prefs.dart';
import 'device_info_service.dart';
import 'reminder_schedule.dart';
import 'reminder_collision_policy.dart';
import 'quran/khatma_store.dart';

class DhikrNotifications {
  DhikrNotifications._();
  static final DhikrNotifications instance = DhikrNotifications._();
  final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  static const int _schedulerVersion = 20;
  static const int notificationLifetimeMs = 5 * 60 * 1000;
  static const MethodChannel _reminderChannel =
      MethodChannel('com.qoout/background');
  Future<void> _scheduleQueue = Future<void>.value();

  Future<void> _serializeSchedule(Future<void> Function() operation) {
    final next = _scheduleQueue.catchError((Object _) {}).then<void>((_) async {
      var acquired = false;
      try {
        if (Platform.isAndroid) {
          for (var attempt = 0; attempt < 300; attempt++) {
            acquired = await _reminderChannel
                    .invokeMethod<bool>('acquireScheduleLease') ??
                false;
            if (acquired) break;
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          if (!acquired) {
            throw StateError(
                'Another scheduler is still running; retry later.');
          }
        }
        final prefs = await QoootPrefs.instance();
        await prefs.reload();
        await _migrateReminderTimes(prefs);
        await operation();
      } catch (_) {
        final prefs = await QoootPrefs.instance();
        await prefs.setInt('notify_schedule_refresh_due_ms', 0);
        rethrow;
      } finally {
        if (acquired) {
          await _reminderChannel.invokeMethod<void>('releaseScheduleLease');
        }
      }
    });
    _scheduleQueue = next;
    return next;
  }

  Future<void> serializeExternalSchedule(Future<void> Function() operation) =>
      _serializeSchedule(operation);

  Future<void> migrateReminderTimes() => _serializeSchedule(() async {});

  Future<void> _migrateReminderTimes(SharedPreferences prefs) async {
    const migration = 'notify_default_times_v180_applied';
    if (prefs.getBool(migration) == true) return;
    const defaults = {
      'notify_window_start_hour': 7,
      'notify_window_start_minute': 0,
      'notify_window_end_hour': 21,
      'notify_window_end_minute': 0,
      'notify_morning_hour': 7,
      'notify_morning_minute': 30,
      'notify_friday_kahf_hour': 9,
      'notify_friday_kahf_minute': 30,
    };
    for (final entry in defaults.entries) {
      if (!await prefs.setInt(entry.key, entry.value)) {
        throw StateError('Could not migrate reminder time: ${entry.key}');
      }
    }
    if (!await prefs.setBool(migration, true)) {
      throw StateError('Could not save reminder time migration');
    }
  }

  String get _timezoneFingerprint =>
      '${tz.local.name}|${DateTime.now().timeZoneOffset.inMinutes}';

  Future<void> _refreshLocalTimezone() async {
    final now = DateTime.now();
    final device = await QooutDeviceInfo.read();
    var identifier = device.timezoneId;
    if (identifier.isEmpty) {
      try {
        identifier = (await FlutterTimezone.getLocalTimezone()).identifier;
      } catch (_) {
        /* Use the device offset below, never an unrelated country. */
      }
    }
    tz.Location? location;
    if (identifier.isNotEmpty) {
      try {
        location = tz.getLocation(identifier);
      } catch (_) {}
    }
    // Firmware aliases or stale tzdata must not silently schedule in Cairo for
    // a device whose wall clock is in a different time zone.
    if (location != null &&
        tz.TZDateTime.from(now, location).timeZoneOffset !=
            now.timeZoneOffset) {
      location = null;
    }
    final offsetMinutes = now.timeZoneOffset.inMinutes;
    final magnitude = offsetMinutes.abs();
    final sign = offsetMinutes < 0 ? '-' : '+';
    // A Java/ZoneId-compatible name also survives the notification plugin's
    // native reboot restore path; an invented zone name would fall back to UTC.
    final fixedName = 'GMT$sign${(magnitude ~/ 60).toString().padLeft(2, '0')}:'
        '${(magnitude % 60).toString().padLeft(2, '0')}';
    location ??= tz.Location(fixedName, const [], const [], [
      tz.TimeZone(now.timeZoneOffset.inMilliseconds,
          isDst: false, abbreviation: now.timeZoneName),
    ]);
    tz.setLocalLocation(location);
  }

  bool _initialized = false;
  bool _exactAllowed = false;
  Future<void>? _initializing;
  void Function(String destination)? _notificationTapHandler;
  String? _pendingNotificationDestination;

  /// Register the app-shell handler. A tap received before the shell is ready
  /// is kept and delivered as soon as the handler is installed.
  void setNotificationTapHandler(void Function(String destination)? handler) {
    _notificationTapHandler = handler;
    final pending = _pendingNotificationDestination;
    if (handler != null && pending != null) {
      _pendingNotificationDestination = null;
      handler(pending);
    }
  }

  void _receiveNotificationTap(NotificationResponse response) {
    _dispatchNotificationDestination(response.payload);
  }

  void _dispatchNotificationDestination(String? payload) {
    final destination =
        (payload ?? '').trim().isEmpty ? 'home' : payload!.trim();
    final handler = _notificationTapHandler;
    if (handler != null) {
      handler(destination);
    } else {
      _pendingNotificationDestination = destination;
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    final pending = _initializing;
    if (pending != null) {
      await pending;
      return;
    }

    final initialization = _initializeInternal();
    _initializing = initialization;
    try {
      await initialization;
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  Future<void> _initializeInternal() async {
    tz_data.initializeTimeZones();
    await _refreshLocalTimezone();
    const android = AndroidInitializationSettings('@drawable/ic_stat_qoout');
    const settings = InitializationSettings(
      android: android,
      iOS: DarwinInitializationSettings(),
    );
    await plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: _receiveNotificationTap,
    );
    try {
      final launchDetails = await plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        _dispatchNotificationDestination(
          launchDetails?.notificationResponse?.payload,
        );
      }
    } catch (_) {
      // Launch details are best-effort; regular notification taps still work.
    }
    try {
      final android = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      _exactAllowed = await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      _exactAllowed = false;
    }
    _initialized = true;
    if (Platform.isAndroid) {
      await _reminderChannel.invokeMethod<void>('ensureScheduleRefresh');
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    // Keep notification permission separate from Android's exact-alarm access.
    // The onboarding screen has a dedicated exact-alarm action, while missing
    // exact access still uses the inexact scheduling fallback safely.
    final notificationsGranted =
        await android?.requestNotificationsPermission();
    await refreshExactAlarmPermission();
    return notificationsGranted ?? true;
  }

  Future<void> refreshExactAlarmPermission() async {
    await initialize();
    try {
      final android = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      _exactAllowed = await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      _exactAllowed = false;
    }
  }

  AndroidScheduleMode get _scheduleMode => _exactAllowed
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  /// Sets the first-run defaults requested for Qoout, asks for notification
  /// permission, then schedules all saved reminders. Existing keys are kept so
  /// this never overwrites a preference that was already configured.
  Future<void> ensureFirstRunDefaults() async {
    final prefs = await QoootPrefs.instance();

    Future<void> setBoolIfMissing(String key, bool value) async {
      if (!prefs.containsKey(key)) await prefs.setBool(key, value);
    }

    Future<void> setIntIfMissing(String key, int value) async {
      if (!prefs.containsKey(key)) await prefs.setInt(key, value);
    }

    Future<void> setStringIfMissing(String key, String value) async {
      if (!prefs.containsKey(key)) await prefs.setString(key, value);
    }

    // Set only missing prayer-related choices even when upgrading an existing install.
    // New installs default to long notification audio. Preserve
    // any existing selection; this migration only fills missing keys.
    await setStringIfMissing('qoout_adhan_delivery', 'notification');
    await setBoolIfMissing('notify_approach_enabled', true);
    await setBoolIfMissing('notify_iqama_enabled', true);
    await setBoolIfMissing('notify_pre_prayer_hadith_enabled', true);
    await setBoolIfMissing('notify_floating_adhkar_enabled', true);
    if (prefs.getBool('qoout_first_run_defaults_applied') ?? false) return;

    await setBoolIfMissing('notify_morning_enabled', true);
    await setIntIfMissing('notify_morning_hour', 7);
    await setIntIfMissing('notify_morning_minute', 30);
    await setIntIfMissing('notify_morning_interval_minutes', 1440);

    await setBoolIfMissing('notify_evening_enabled', true);
    await setIntIfMissing('notify_evening_hour', 16);
    await setIntIfMissing('notify_evening_minute', 30);
    await setIntIfMissing('notify_evening_interval_minutes', 1440);

    await setBoolIfMissing('notify_salawat_enabled', true);
    await setStringIfMissing('notify_salawat_sound', 'peace_on_mohamed_1');
    await setBoolIfMissing('notify_salawat_spoken', true);
    await setIntIfMissing('notify_salawat_interval_minutes', 180);
    await setIntIfMissing('notify_window_start_hour', 7);
    await setIntIfMissing('notify_window_start_minute', 0);
    await setIntIfMissing('notify_window_end_hour', 21);
    await setIntIfMissing('notify_window_end_minute', 0);

    await setBoolIfMissing('notify_friday_kahf_enabled', true);
    await setIntIfMissing('notify_friday_kahf_hour', 9);
    await setIntIfMissing('notify_friday_kahf_minute', 30);
    await setBoolIfMissing('notify_prayer_enabled', false); // obsolete queue

    // Voice defaults use the recordings now shipped in Qoout's azan folder.
    await setStringIfMissing('azan_mode_fajr', 'auto');
    await setStringIfMissing('azan_mode_dhuhr', 'auto');
    await setStringIfMissing('azan_mode_asr', 'auto');
    await setStringIfMissing('azan_mode_maghrib', 'auto');
    await setStringIfMissing('azan_mode_isha', 'auto');
    for (final prayer in const ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
      final key = 'azan_voice_$prayer';
      final existing = prefs.getString(key);
      final resolved = AdhanVoiceCatalog.resolveForPrayer(prayer, existing);
      if (existing != resolved) await prefs.setString(key, resolved);
    }
    if (!prefs.containsKey('adhan_stop_control_mode')) {
      await prefs.setString('adhan_stop_control_mode', 'notification_mute');
    }

    await prefs.setBool('qoout_first_run_defaults_applied', true);
  }

  Future<bool> applyFirstRunDefaults() async {
    await ensureFirstRunDefaults();
    var notificationsGranted = false;
    try {
      notificationsGranted = await requestPermission();
    } catch (_) {
      // Permission can be granted later from Android settings.
    }
    await rescheduleSavedSettings();
    return notificationsGranted;
  }

  /// Shows a one-time alert when a newer public APK release is discovered.
  Future<void> showUpdateAvailableNotification({
    required String version,
    required List<String> releaseNotes,
  }) async {
    await initialize();
    final notes = releaseNotes.take(5).join(' • ');
    final body = notes.isEmpty
        ? 'يتوفر إصدار جديد من تطبيق قُوت.'
        : 'يتوفر إصدار جديد من قُوت ($version): $notes';
    await plugin.show(
      99001,
      'تحديث جديد لتطبيق قُوت',
      'يتوفر الآن الإصدار $version. اضغط لعرض التفاصيل والتثبيت.',
      NotificationDetails(
        android: AndroidNotificationDetails(
          'qoout_updates_v2',
          'تحديثات التطبيق',
          channelDescription: 'تنبيهات توفر إصدارات جديدة من قُوت',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          ticker: 'تحديث جديد لتطبيق قُوت',
          playSound: true,
          icon: '@drawable/ic_stat_qoout',
          styleInformation: BigTextStyleInformation(
            body,
            contentTitle: 'تحديث جديد لتطبيق قُوت',
            summaryText: 'Qoout Updates',
          ),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: 'app_update',
    );
  }

  Future<void> _cancelIds(Iterable<int> ids) async {
    final uniqueIds = ids.toSet().toList(growable: false);
    if (uniqueIds.isEmpty) return;
    // Dispatch cancellations together instead of waiting for each platform
    // channel round-trip one by one.
    await Future.wait(uniqueIds.map((id) => plugin.cancel(id)));
  }

  Future<void> _cancelRange(int first, int last) async {
    await _cancelIds(
        List<int>.generate(last - first + 1, (index) => first + index));
  }

  Future<void> _scheduleOne({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required String channelId,
    required String channelName,
    String payload = 'home',
    List<Map<String, Object>>? nativeEvents,
    Duration maxDelay = const Duration(minutes: 10),
  }) async {
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    if (Platform.isAndroid && nativeEvents != null) {
      nativeEvents.add(TimedReminders.event(
          id: id,
          when: when,
          title: title,
          body: body,
          channelId: channelId,
          channelName: channelName,
          payload: payload,
          maxDelay: maxDelay));
      return;
    }
    await plugin.zonedSchedule(
      id,
      title,
      body,
      when,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'تذكيرات تطبيق قُوت',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          ticker: title,
          timeoutAfter: notificationLifetimeMs,
          icon: '@drawable/ic_stat_qoout',
          playSound: true,
          styleInformation: BigTextStyleInformation(
            body,
            contentTitle: title,
            summaryText: channelName,
          ),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: _scheduleMode,
      payload: payload,
    );
  }

  // One recurring local-time notification keeps the daily wird reminder
  // active across restarts without filling the rolling notification queue.
  Future<void> _scheduleKhatmaReminder(SharedPreferences prefs) async {
    const id = 190000;
    if (!Platform.isAndroid) await plugin.cancel(id);
    final plan = KhatmaStore.planFromPreferences(prefs);
    if (plan == null || plan.isComplete || !plan.reminderEnabled) {
      await TimedReminders.replace('khatma', []);
      return;
    }
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day,
        plan.reminderHour, plan.reminderMinute);
    if (!next.isAfter(now)) {
      // Construct the next civil date so DST cannot shift the chosen hour.
      next = tz.TZDateTime(tz.local, now.year, now.month, now.day + 1,
          plan.reminderHour, plan.reminderMinute);
    }
    if (Platform.isAndroid) {
      final event = TimedReminders.event(
          id: id,
          when: next,
          title: 'وردك اليومي من القرآن',
          body: 'حان وقت وردك اليومي. افتح الختمة وتابع قراءتك.',
          channelId: 'qoout_khatma_daily_v1',
          channelName: 'الورد اليومي من القرآن',
          payload: 'quran_khatma');
      event['repeatDays'] = 1;
      await TimedReminders.replace('khatma', [event]);
      return;
    }
    await plugin.zonedSchedule(
      id,
      'وردك اليومي من القرآن',
      'حان وقت وردك اليومي. افتح الختمة وتابع قراءتك.',
      next,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'qoout_khatma_daily_v1',
          'الورد اليومي من القرآن',
          channelDescription: 'تذكير الورد اليومي للختمة',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          icon: '@drawable/ic_stat_qoout',
          timeoutAfter: notificationLifetimeMs,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: _scheduleMode,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: 'quran_khatma',
    );
  }

  Future<void> saveReminderValue(String key, Object value) async {
    final prefs = await QoootPrefs.instance();
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is int) {
      await prefs.setInt(key, value);
    } else {
      throw ArgumentError.value(
          value, 'value', 'Only bool and int reminder values are supported.');
    }
  }

  Future<void> scheduleReminderGroup(
    String group, {
    String? windowedKey,
    bool rebuildAllWindowed = false,
  }) =>
      _serializeSchedule(() => _scheduleReminderGroupInternal(
            group,
            windowedKey: windowedKey,
            rebuildAllWindowed: rebuildAllWindowed,
          ));

  Future<void> _scheduleReminderGroupInternal(
    String group, {
    String? windowedKey,
    bool rebuildAllWindowed = false,
  }) async {
    await initialize();
    await _refreshLocalTimezone();
    await refreshExactAlarmPermission();
    final prefs = await QoootPrefs.instance();

    // Upgrade the old monolithic notification queue once. Pending cancellation is a single
    // platform call and replaces the former 2,500 individual cancellation calls.
    if ((prefs.getInt('notify_scheduler_schema_version') ?? 1) <
            _schedulerVersion ||
        prefs.getString('notify_schedule_timezone_v5') !=
            _timezoneFingerprint ||
        prefs.getBool('notify_schedule_exact_v5') != _exactAllowed) {
      await _rescheduleSavedSettingsInternal();
      return;
    }

    switch (group) {
      case 'windowed':
        await _scheduleWindowedReminders(
          prefs,
          rebuildAll: rebuildAllWindowed,
          onlyGroup: rebuildAllWindowed ? null : (windowedKey ?? 'morning'),
        );
        break;
      case 'friday':
        await _scheduleFridayKahf(prefs);
        break;
      case 'quran_khatma':
        await _scheduleKhatmaReminder(prefs);
        break;
      case 'prayer_content':
        final lat = prefs.getDouble('prayer_latitude');
        final lon = prefs.getDouble('prayer_longitude');
        if (lat != null && lon != null) {
          await _schedulePrayerContentOnly(lat, lon, prefs);
          await _scheduleWindowedReminders(prefs, rebuildAll: true);
          await FloatingAdhkarService.rebuildUnderLease();
        } else {
          await _cancelRange(11000, 11069);
          await TimedReminders.replace('prayer', []);
        }
        break;
      default:
        throw ArgumentError.value(group, 'group', 'Unknown reminder group.');
    }
  }

  Future<void> saveAzanPreference({
    required String prayerKey,
    required String mode,
    required String voice,
  }) async {
    const supported = {'fajr', 'dhuhr', 'asr', 'maghrib', 'isha'};
    if (!supported.contains(prayerKey)) {
      throw ArgumentError.value(prayerKey, 'prayerKey');
    }
    final prefs = await QoootPrefs.instance();
    await prefs.setString('azan_mode_$prayerKey', mode);
    await prefs.setString(
      'azan_voice_$prayerKey',
      AdhanVoiceCatalog.resolveForPrayer(prayerKey, voice),
    );
  }

  Future<void> scheduleSinglePrayerAdhan(String prayerKey) =>
      _serializeSchedule(() => _scheduleSinglePrayerAdhan(prayerKey));

  Future<void> _scheduleSinglePrayerAdhan(String prayerKey) async {
    await initialize();
    final prefs = await QoootPrefs.instance();
    const prayers = <({String key, String ar, String en})>[
      (key: 'fajr', ar: 'الفجر', en: 'Fajr'),
      (key: 'dhuhr', ar: 'الظهر', en: 'Dhuhr'),
      (key: 'asr', ar: 'العصر', en: 'Asr'),
      (key: 'maghrib', ar: 'المغرب', en: 'Maghrib'),
      (key: 'isha', ar: 'العشاء', en: 'Isha'),
    ];
    final prayerIndex = prayers.indexWhere((prayer) => prayer.key == prayerKey);
    if (prayerIndex < 0) throw ArgumentError.value(prayerKey, 'prayerKey');

    const firstId = 310000;
    final replacementIds =
        List<int>.generate(36, (day) => firstId + day * 5 + prayerIndex);
    if (!Platform.isAndroid) await _cancelIds(replacementIds);

    final lat = prefs.getDouble('prayer_latitude');
    final lon = prefs.getDouble('prayer_longitude');
    final nativeAlarms = <Map<String, Object>>[];
    final systemJobs = <Future<void>>[];
    if (lat != null && lon != null) {
      final prayer = prayers[prayerIndex];
      final coords = Coordinates(lat, lon);
      final params = CalculationMethod.egyptian.getParameters()
        ..madhab = Madhab.shafi;
      final now = tz.TZDateTime.now(tz.local);
      final offsets = PrayerTimeAdjustments.read(prefs);
      var storedMode = prefs.getString('azan_mode_$prayerKey') ?? 'off';
      if (storedMode == 'auto') storedMode = 'adhan';
      final voice = AdhanVoiceCatalog.resolveForPrayer(
        prayerKey,
        prefs.getString('azan_voice_$prayerKey'),
      );

      if (storedMode != 'off') {
        for (var day = -1; day <= (Platform.isAndroid ? 14 : 7); day++) {
          final date = DateTime(now.year, now.month, now.day + day);
          final times = PrayerTimes(coords, DateComponents.from(date), params);
          final rawTime = switch (prayerKey) {
            'fajr' => times.fajr,
            'dhuhr' => times.dhuhr,
            'asr' => times.asr,
            'maghrib' => times.maghrib,
            _ => times.isha,
          };
          final adjusted =
              PrayerTimeAdjustments.apply(rawTime, prayerKey, offsets);
          final when = tz.TZDateTime.from(adjusted, tz.local);
          if (!when.isAfter(Platform.isAndroid ? now.subtract(const Duration(minutes: 30)) : now) || when.isAfter(now.add(Duration(days: Platform.isAndroid ? 14 : 7)))) continue;
          final id = firstId + reminderDaySlot(date) * 5 + prayerIndex;

          if (Platform.isAndroid) {
            nativeAlarms.add({
              'id': id,
              'atMillis': when.millisecondsSinceEpoch,
              'voice': storedMode == 'system'
                  ? AdhanVoiceCatalog.systemNotification
                  : voice,
              'prayer': prayer.ar,
            });
          } else {
            final details = AndroidNotificationDetails(
              'qoout_prayer_system_${prayer.key}',
              'تنبيه صلاة ${prayer.ar}',
              channelDescription:
                  'تنبيه بصوت إشعارات الهاتف لصلاة ${prayer.ar}',
              importance: Importance.max,
              priority: Priority.max,
              playSound: true,
              timeoutAfter: notificationLifetimeMs,
              icon: '@drawable/ic_stat_qoout',
              category: AndroidNotificationCategory.alarm,
              visibility: NotificationVisibility.public,
            );
            systemJobs.add(plugin.zonedSchedule(
              id,
              'حان وقت صلاة ${prayer.ar}',
              'حان الآن وقت صلاة ${prayer.ar}.',
              when,
              NotificationDetails(
                  android: details, iOS: const DarwinNotificationDetails()),
              androidScheduleMode: _scheduleMode,
            ));
          }
        }
      }
    }

    if (Platform.isAndroid) {
      await AdhanAudioService.updateAlarms(nativeAlarms,
          replaceIds: replacementIds);
    }
    await Future.wait(systemJobs);
    await prefs.setInt('adhan_playback_backend_version', 2);
    final currentDue = prefs.getInt('notify_schedule_refresh_due_ms') ?? 0;
    final adhanDue =
        DateTime.now().add(Duration(hours: Platform.isAndroid ? 48 : 12)).millisecondsSinceEpoch;
    if (currentDue == 0 || adhanDue < currentDue) {
      await prefs.setInt('notify_schedule_refresh_due_ms', adhanDue);
    }
  }

  /// Rebuilds only the selected prayer's adhan alarms and its related
  /// pre-prayer content reminders. Other prayer queues remain untouched.
  Future<void> scheduleSinglePrayerTiming(String prayerKey) =>
      _serializeSchedule(() => _scheduleSinglePrayerTiming(prayerKey));

  Future<void> _scheduleSinglePrayerTiming(String prayerKey) async {
    const supported = {'fajr', 'dhuhr', 'asr', 'maghrib', 'isha'};
    if (!supported.contains(prayerKey)) {
      throw ArgumentError.value(prayerKey, 'prayerKey');
    }

    await initialize();
    final prefs = await QoootPrefs.instance();
    final latitude = prefs.getDouble('prayer_latitude');
    final longitude = prefs.getDouble('prayer_longitude');
    if (latitude == null || longitude == null) return;

    await _scheduleSinglePrayerAdhan(prayerKey);

    await _schedulePrayerContentOnly(latitude, longitude, prefs);
    await _scheduleWindowedReminders(prefs, rebuildAll: true);
    await FloatingAdhkarService.rebuildUnderLease();
  }

  /// Prayer silence windows are based on adjusted prayer times, not fixed clock hours.
  /// They are persisted for the native reminder receiver as a second line of defense
  /// against older pending intents and Android alarms delivered after rescheduling.
  Future<List<({DateTime start, DateTime end})>> _prayerQuietWindows(
      SharedPreferences prefs) async {
    final latitude = prefs.getDouble('prayer_latitude');
    final longitude = prefs.getDouble('prayer_longitude');
    if (latitude == null || longitude == null) {
      final hadWidgetCalendar = prefs.containsKey('qoout_prayer_widget_calendar_v1');
      if (hadWidgetCalendar) await prefs.remove('qoout_prayer_widget_calendar_v1');
      if (prefs.containsKey('notify_prayer_quiet_windows_v1')) {
        await prefs.remove('notify_prayer_quiet_windows_v1');
        await _refreshNextPrayerWidget();
      } else if (hadWidgetCalendar) {
        await _refreshNextPrayerWidget();
      }
      return [];
    }
    final offsets = PrayerTimeAdjustments.read(prefs);
    final params = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
    final coords = Coordinates(latitude, longitude);
    final now = DateTime.now();
    final windows = <({DateTime start, DateTime end})>[];
    final widgetDays = <List<int>>[];
    final rawTimes = <PrayerTimes>[
      for (var day = -1; day <= 16; day++)
        PrayerTimes(coords, DateComponents.from(
          DateTime(now.year, now.month, now.day + day),
        ), params),
    ];
    for (var day = -1; day <= 15; day++) {
      final date = DateTime(now.year, now.month, now.day + day);
      final times = rawTimes[day + 1];
      final prayerTimes = <String, DateTime>{
        'fajr': times.fajr, 'dhuhr': times.dhuhr, 'asr': times.asr,
        'maghrib': times.maghrib, 'isha': times.isha,
      };
      if (Platform.isAndroid) {
        final adjusted = prayerTimes.map((key, value) =>
          MapEntry(key, PrayerTimeAdjustments.apply(value, key, offsets)));
        final sunset = adjusted['maghrib']!;
        final tomorrowFajr = PrayerTimeAdjustments.apply(rawTimes[day + 2].fajr, 'fajr', offsets);
        final nightMs = tomorrowFajr.difference(sunset).inMilliseconds;
        widgetDays.add([
          date.year * 10000 + date.month * 100 + date.day,
          adjusted['fajr']!.millisecondsSinceEpoch,
          times.sunrise.millisecondsSinceEpoch,
          times.sunrise.add(const Duration(minutes: 20)).millisecondsSinceEpoch,
          adjusted['dhuhr']!.millisecondsSinceEpoch,
          adjusted['asr']!.millisecondsSinceEpoch,
          sunset.millisecondsSinceEpoch,
          adjusted['isha']!.millisecondsSinceEpoch,
          sunset.millisecondsSinceEpoch + nightMs ~/ 3,
          sunset.millisecondsSinceEpoch + nightMs ~/ 2,
          sunset.millisecondsSinceEpoch + nightMs * 2 ~/ 3,
        ]);
      }
      for (final entry in prayerTimes.entries) {
        final at = PrayerTimeAdjustments.apply(entry.value, entry.key, offsets);
        final iqamaMinutes = hasIqamaOn(entry.key, date)
            ? (prefs.getInt('iqama_minutes_${entry.key}') ?? defaultIqamaMinutes[entry.key]!).clamp(1, 180).toInt()
            : 0;
        windows.add((
          start: at.subtract(const Duration(minutes: 10)),
          end: at.add(Duration(minutes: iqamaMinutes + 10)),
        ));
      }
    }
    final calendar = jsonEncode([
      for (final window in windows)
        [window.start.millisecondsSinceEpoch, window.end.millisecondsSinceEpoch],
    ]);
    var refreshWidgets = false;
    if (Platform.isAndroid) {
      final widgetCalendar = jsonEncode({
        'latitude': latitude,
        'longitude': longitude,
        'timezone': _timezoneFingerprint,
        'days': widgetDays,
      });
      if (prefs.getString('qoout_prayer_widget_calendar_v1') != widgetCalendar) {
        await prefs.setString('qoout_prayer_widget_calendar_v1', widgetCalendar);
        refreshWidgets = true;
      }
    }
    if (prefs.getString('notify_prayer_quiet_windows_v1') != calendar) {
      await prefs.setString('notify_prayer_quiet_windows_v1', calendar);
      refreshWidgets = true;
    }
    if (refreshWidgets) await _refreshNextPrayerWidget();
    return windows;
  }

  Future<void> _refreshNextPrayerWidget() async {
    if (!Platform.isAndroid) return;
    try {
      await _reminderChannel.invokeMethod<void>('refreshNextPrayerWidget');
    } on PlatformException {
      // The optional launcher widget must not interrupt prayer scheduling.
    } on MissingPluginException {
      // This engine may be running without the Android schedule bridge.
    }
  }

  Future<void> _scheduleWindowedReminders(
    SharedPreferences prefs, {
    required bool rebuildAll,
    String? onlyGroup,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    final startMinute = (prefs.getInt('notify_window_start_hour') ?? prefs.getInt('notify_salawat_start_hour') ?? 7) * 60 +
        (prefs.getInt('notify_window_start_minute') ?? prefs.getInt('notify_salawat_start_minute') ?? 0);
    final endMinute = (prefs.getInt('notify_window_end_hour') ?? prefs.getInt('notify_salawat_end_hour') ?? 21) * 60 +
        (prefs.getInt('notify_window_end_minute') ?? prefs.getInt('notify_salawat_end_minute') ?? 0);

    final quietWindows = await _prayerQuietWindows(prefs);
    final patterns = <({
      String key,
      bool enabled,
      int idBase,
      String title,
      String body,
      int interval,
      int firstMinute,
      String channelId,
      String channelName,
      String payload,
    })>[
      (
        key: 'morning',
        enabled: prefs.getBool('notify_morning_enabled') ?? false,
        idBase: 1000000,
        title: 'أذكار الصباح',
        body: 'ابدأ يومك بذكر الله تعالى، واجعل لسانك رطبًا بذكره.',
        interval: (prefs.getInt('notify_morning_interval_minutes') ?? 1440)
            .clamp(10, 1440),
        firstMinute: (prefs.getInt('notify_morning_hour') ?? 7) * 60 +
            (prefs.getInt('notify_morning_minute') ?? 30),
        channelId: 'dhikr_morning_v2',
        channelName: 'أذكار الصباح',
        payload: 'dhikr_morning',
      ),
      (
        key: 'evening',
        enabled: prefs.getBool('notify_evening_enabled') ?? false,
        idBase: 1030000,
        title: 'أذكار المساء',
        body: 'اختم يومك بذكر الله تعالى والطمأنينة.',
        interval: (prefs.getInt('notify_evening_interval_minutes') ?? 1440)
            .clamp(10, 1440),
        firstMinute: (prefs.getInt('notify_evening_hour') ?? 16) * 60 +
            (prefs.getInt('notify_evening_minute') ?? 30),
        channelId: 'dhikr_evening_v2',
        channelName: 'أذكار المساء',
        payload: 'dhikr_evening',
      ),
      (
        key: 'salawat',
        enabled: prefs.getBool('notify_salawat_enabled') ?? false,
        idBase: 1060000,
        title: 'الصلاة على النبي ﷺ',
        body: 'اللهم صل وسلم وبارك على نبينا محمد ﷺ.',
        interval: (prefs.getInt('notify_salawat_interval_minutes') ?? 60)
            .clamp(20, 1440),
        firstMinute: startMinute,
        channelId: 'dhikr_salawat_priority_v3',
        channelName: 'الصلاة على النبي ﷺ',
        payload: 'dhikr',
      ),
    ];
    final until = now.add(Duration(days: Platform.isAndroid ? 14 : 7));
    final adhkarDueMillis = <int>{};
    for (final pattern in patterns) {
      final daily = pattern.key != 'salawat';
      final horizon = daily || Platform.isAndroid ? until : now.add(const Duration(hours: 24));
      // A daily occurrence just before now may still be awaiting the end of quiet time.
      final earliest = Platform.isAndroid ? now.subtract(const Duration(minutes: 30)) : now;
      final from = daily ? earliest.subtract(const Duration(days: 1)) : earliest;
      final candidates = buildReminderOccurrences(
        now: from, until: horizon, budget: 2400,
        firstMinute: pattern.firstMinute, intervalMinutes: pattern.interval,
        windowStartMinute: startMinute, windowEndMinute: endMinute,
      );
      final occurrences = applyPrayerQuietTimes(
        candidates, quietWindows, defer: daily, now: earliest, until: horizon,
        windowStart: startMinute, windowEnd: endMinute,
      );
      if (daily && pattern.enabled) {
        adhkarDueMillis.addAll(occurrences.map((e) => e.when.millisecondsSinceEpoch));
      }
      if (!rebuildAll && pattern.key != onlyGroup && pattern.key != 'salawat') continue;
      final idsKey = 'notify_${pattern.key}_scheduled_ids_v3';
      if (!Platform.isAndroid) await _cancelIds((prefs.getStringList(idsKey) ?? const []).map(int.parse));
      if (!pattern.enabled) {
        if (Platform.isAndroid) {
          await _reminderChannel.invokeMethod<int>('replaceDhikrReminders', {
            'group': pattern.key,
            'events': <Map<String, Object>>[],
          });
        }
        await prefs.setStringList(idsKey, const []);
        continue;
      }

      final adjustedOccurrences = <ReminderOccurrence>[];
      for (final occurrence in occurrences) {
        final shifted = pattern.key == 'salawat'
            ? separateSalawatFromAdhkar(
                occurrence.when,
                adhkarDueMillis,
                // General adhkar use a separate native queue,
                // but both queues share the same clock window. Its saved
                // recurrence lets us stagger even an already-pending alarm.
                floatingEnabled:
                    prefs.getBool('notify_floating_adhkar_enabled') ?? false,
                floatingWindowStartMinute: startMinute,
                floatingWindowEndMinute: endMinute,
                floatingIntervalMinutes:
                    (prefs.getInt('notify_floating_adhkar_interval_minutes') ?? 60)
                        .clamp(20, 1440).toInt(),
              )
            : occurrence.when;
        // A collision shift must never move the reminder into the prayer
        // quiet window (where Android's receiver would suppress it anyway).
        if (quietWindows.any((window) =>
            !shifted.isBefore(window.start) && shifted.isBefore(window.end))) {
          continue;
        }
        if (shifted.isAfter(horizon)) continue;
        adjustedOccurrences.add(ReminderOccurrence(
          when: shifted,
          maxDelay: occurrence.maxDelay,
        ));
      }
      final events = [
        for (var i = 0; i < adjustedOccurrences.length; i++)
          (id: reminderMinuteId(pattern.idBase, adjustedOccurrences[i].when), when: adjustedOccurrences[i].when),
      ];
      final ids = events.map((event) => event.id).toList(growable: false);
      if (!Platform.isAndroid) {
        await prefs.setStringList(
          idsKey, ids.map((id) => id.toString()).toList());
      }
      if (Platform.isAndroid) {
        await _reminderChannel.invokeMethod<int>('replaceDhikrReminders', {
          'group': pattern.key,
          'events': [
            for (var i = 0; i < events.length; i++)
              {
                'id': events[i].id,
                'atMillis': events[i].when.millisecondsSinceEpoch,
                'zone': tz.local.name,
                'year': events[i].when.year,
                'month': events[i].when.month,
                'day': events[i].when.day,
                'hour': events[i].when.hour,
                'minute': events[i].when.minute,
                'second': events[i].when.second,
                'maxDelayMs': adjustedOccurrences[i].maxDelay.inMilliseconds,
                'title': pattern.title,
                'body': pattern.body,
                'payload': pattern.payload,
                'channelId': pattern.channelId,
                'channelName': pattern.channelName,
                if (pattern.key == 'salawat' &&
                    (prefs.getString('notify_salawat_sound') ?? (prefs.getBool('notify_salawat_spoken') == false ? 'system' : 'peace_on_mohamed_1')) != 'system')
                  'soundAsset': prefs.getString('notify_salawat_sound') ?? 'peace_on_mohamed_1',
              },
          ],
        });
      } else {
        await Future.wait(events.map((event) => _scheduleOne(
              id: event.id,
              title: pattern.title,
              body: pattern.body,
              when: event.when,
              channelId: pattern.channelId,
              channelName: pattern.channelName,
              payload: pattern.payload,
            )));
      }
    }
    final candidate = now.add(Duration(hours: Platform.isAndroid ? 48 : 12)).millisecondsSinceEpoch;
    final previous = prefs.getInt('notify_schedule_refresh_due_ms') ?? 0;
    await prefs.setInt('notify_schedule_refresh_due_ms', earlierRefresh(previous, candidate));
  }

  Future<void> _scheduleFridayKahf(SharedPreferences prefs) async {
    const idsKey = 'notify_friday_scheduled_ids_v3';
    if (!Platform.isAndroid) await _cancelIds((prefs.getStringList(idsKey) ?? const []).map(int.parse));
    if (!(prefs.getBool('notify_friday_kahf_enabled') ?? false)) {
      await prefs.setStringList(idsKey, const []);
      await TimedReminders.replace('friday', []);
      return;
    }

    final hour = prefs.getInt('notify_friday_kahf_hour') ?? 9;
    final minute = prefs.getInt('notify_friday_kahf_minute') ?? 30;
    final today = tz.TZDateTime.now(tz.local);
    final daysUntilFriday = (DateTime.friday - today.weekday) % 7;
    var nextFriday = tz.TZDateTime(tz.local, today.year, today.month,
        today.day + daysUntilFriday, hour, minute);
    if (!nextFriday.isAfter(today)) {
      nextFriday = reminderCivilDay(nextFriday, 7, hour: hour, minute: minute);
    }
    final jobs = <Future<void>>[];
    final nativeEvents = <Map<String, Object>>[];
    final ids = <String>[];
    for (var week = 0; week < (Platform.isAndroid ? 1 : 2); week++) {
      final id = 15000 + week;
      ids.add(id.toString());
      jobs.add(_scheduleOne(
        id: id,
        title: 'تذكير يوم الجمعة: سورة الكهف',
        body:
            'لا تنسَ قراءة سورة الكهف اليوم؛ من قرأها يوم الجمعة أضاء له من النور ما بين الجمعتين.',
        when:
            reminderCivilDay(nextFriday, 7 * week, hour: hour, minute: minute),
        nativeEvents: nativeEvents,
        channelId: 'qoout_friday_kahf_v2',
        channelName: 'تذكير سورة الكهف يوم الجمعة',
        payload: 'home',
      ));
    }
    await Future.wait(jobs);
    for (final event in nativeEvents) { event['repeatDays'] = 7; }
    await TimedReminders.replace('friday', nativeEvents);
    await prefs.setStringList(idsKey, ids);
  }

  String _hadithForPrayer(int prayerIndex, DateTime date) {
    // Only narrations with reliable grading are used here. Alternatives rotate
    // deterministically by date so the user does not receive the same text daily.
    if (prayerIndex == 0 && date.weekday == DateTime.friday) {
      return 'قال رسول الله ﷺ: «أَفْضَلُ الصَّلَوَاتِ عِنْدَ اللَّهِ صَلَاةُ الصُّبْحِ يَوْمَ الْجُمُعَةِ فِي جَمَاعَةٍ». صححه الألباني في السلسلة الصحيحة (1566).';
    }
    const byPrayer = <List<String>>[
      [
        'قال رسول الله ﷺ: «مَنْ صَلَّى الصُّبْحَ فَهُوَ فِي ذِمَّةِ اللَّهِ». رواه مسلم (657).',
        'قال رسول الله ﷺ: «رَكْعَتَا الْفَجْرِ خَيْرٌ مِنَ الدُّنْيَا وَمَا فِيهَا». رواه مسلم (725).',
        'قال رسول الله ﷺ: «بَشِّرِ الْمَشَّائِينَ فِي الظُّلَمِ إِلَى الْمَسَاجِدِ بِالنُّورِ التَّامِّ يَوْمَ الْقِيَامَةِ». رواه ابن ماجه (780)، وصححه الألباني لغيره.',
      ],
      [
        'قال رسول الله ﷺ: «إِنَّهَا سَاعَةٌ تُفْتَحُ فِيهَا أَبْوَابُ السَّمَاءِ، فَأُحِبُّ أَنْ يَصْعَدَ لِي فِيهَا عَمَلٌ صَالِحٌ». رواه الترمذي (478)، وحسنه الترمذي وصححه الألباني.',
        'قال رسول الله ﷺ: «مَنْ حَافَظَ عَلَى أَرْبَعِ رَكَعَاتٍ قَبْلَ الظُّهْرِ وَأَرْبَعٍ بَعْدَهَا حَرَّمَهُ اللَّهُ عَلَى النَّارِ». رواه أبو داود (1269) والترمذي (428)، وهو صحيح.',
      ],
      [
        'قال رسول الله ﷺ: «إِنَّكُمْ سَتَرَوْنَ رَبَّكُمْ كَمَا تَرَوْنَ هَذَا الْقَمَرَ، لَا تُضَامُونَ فِي رُؤْيَتِهِ، فَإِنِ اسْتَطَعْتُمْ أَنْ لَا تُغْلَبُوا عَلَى صَلَاةٍ قَبْلَ طُلُوعِ الشَّمْسِ وَقَبْلَ غُرُوبِهَا فَافْعَلُوا». متفق عليه؛ البخاري (554) ومسلم (633).',
      ],
      [
        'قال رسول الله ﷺ: «أَبْشِرُوا؛ هَذَا رَبُّكُمْ قَدْ فَتَحَ بَابًا مِنْ أَبْوَابِ السَّمَاءِ، يُبَاهِي بِكُمُ الْمَلَائِكَةَ، يَقُولُ: انْظُرُوا إِلَى عِبَادِي، قَدْ قَضَوْا فَرِيضَةً، وَهُمْ يَنْتَظِرُونَ أُخْرَى». رواه ابن ماجه (801)، وهو صحيح.',
      ],
      [
        'قال رسول الله ﷺ: «مَنْ صَلَّى الْعِشَاءَ فِي جَمَاعَةٍ فَكَأَنَّمَا قَامَ نِصْفَ اللَّيْلِ». رواه مسلم (656).',
        'قال رسول الله ﷺ: «إِنَّ أَثْقَلَ صَلَاةٍ عَلَى الْمُنَافِقِينَ صَلَاةُ الْعِشَاءِ وَصَلَاةُ الْفَجْرِ، وَلَوْ يَعْلَمُونَ مَا فِيهِمَا لَأَتَوْهُمَا وَلَوْ حَبْوًا». متفق عليه.',
      ],
    ];
    final choices = byPrayer[prayerIndex];
    final dayNumber = calendarDayIndex(date);
    return choices[dayNumber % choices.length];
  }

  Future<void> _scheduleSpokenPrayerAlerts(double latitude, double longitude, SharedPreferences prefs) async {
    final now = tz.TZDateTime.now(tz.local);
    final offsets = PrayerTimeAdjustments.read(prefs);
    final params = CalculationMethod.egyptian.getParameters()..madhab = Madhab.shafi;
    const names = {'fajr':'الفجر','dhuhr':'الظهر','asr':'العصر','maghrib':'المغرب','isha':'العشاء'};
    const sounds = {'fajr':'Fajr','dhuhr':'Dhuhr','asr':'Asr','maghrib':'Maghrib','isha':'Isha'};
    for (final group in ['approach', 'post_adhan', 'iqama']) {
      final events = <Map<String, Object>>[];
      if (group == 'post_adhan' ? (prefs.getBool('notify_iqama_enabled') == true)
          : prefs.getBool('notify_${group}_enabled') == true) {
        for (var day = -1; day <= (Platform.isAndroid ? 14 : 7); day++) {
          final date = DateTime(now.year, now.month, now.day + day);
          final pt = PrayerTimes(Coordinates(latitude, longitude), DateComponents.from(date), params);
          final times = {'fajr':pt.fajr,'dhuhr':pt.dhuhr,'asr':pt.asr,'maghrib':pt.maghrib,'isha':pt.isha};
          var index = 0;
          for (final key in names.keys) {
            final iqamaDelay = (prefs.getInt('iqama_minutes_$key') ?? defaultIqamaMinutes[key]!).clamp(1, 180).toInt();
            final prayerAt = tz.TZDateTime.from(PrayerTimeAdjustments.apply(times[key]!, key, offsets), tz.local);
            // Preserve the slot even when a prayer has no iqama or backup counter.
            final id = (group == 'approach' ? 320000 : group == 'post_adhan' ? 322000 : 321000) + reminderDaySlot(date) * 5 + index++;
            if (group != 'approach' && !hasIqamaOn(key, date)) continue;
            final fridayApproach = group == 'approach' &&
                key == 'dhuhr' && date.weekday == DateTime.friday;
            final tz.TZDateTime? when = group == 'post_adhan'
                ? PostAdhanNotificationPolicy.firstVisibleAt(prayerAt, iqamaDelay)
                : prayerAt.add(Duration(minutes: group == 'approach'
                    ? -(prefs.getInt('notify_approach_minutes') ?? defaultPrayerApproachMinutes)
                    : iqamaDelay));
            // Short iqama intervals can still show a counter on playback completion.
            if (when == null || !when.isAfter(Platform.isAndroid ? now.subtract(const Duration(minutes: 30)) : now) || when.isAfter(now.add(Duration(days: Platform.isAndroid ? 14 : 7)))) continue;
            // The approach notification is intentionally location-free.
            // The platform shows its live red countdown via countdownToMillis;
            // the hadith starts directly after the prayer's displayed time.
            final hijri = HijriCalendar.fromDate(date);
            const hijriMonths = [
              'محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر',
              'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان',
              'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة',
            ];
            final dateLabel = '${hijri.hDay.toString().padLeft(2, '0')} '
                '${hijriMonths[hijri.hMonth - 1]}';
            final hour12 = prayerAt.hour % 12 == 0 ? 12 : prayerAt.hour % 12;
            final clock = '${hour12.toString().padLeft(2, '0')}:'
                '${prayerAt.minute.toString().padLeft(2, '0')} '
                '${prayerAt.hour < 12 ? 'ص' : 'م'}';
            events.add({...TimedReminders.event(id:id, when:when,
              title: group == 'approach'
                  ? (fridayApproach ? 'اقتربت صلاة الجمعة' : '$dateLabel | صلاة ${names[key]}')
                  : group == 'post_adhan' ? 'من الأذان إلى إقامة صلاة ${names[key]}'
                  : 'موعد إقامة صلاة ${names[key]}',
              body: group == 'approach'
                  ? '${fridayApproach ? 'الجمعة' : names[key]}، $clock\n${_hadithForPrayer(index - 1, date)}'
                  : group == 'post_adhan' ? 'مضى من أذان ${names[key]}، الإقامة بعد $iqamaDelay دقيقة'
                  : 'حان موعد الإقامة حسب المدة التي حددتها',
              channelId: group == 'post_adhan' ? 'qoout_post_adhan_elapsed_v1' : 'qoout_spoken_reminders_v1',
              channelName: group == 'post_adhan' ? 'الوقت بين الأذان والإقامة' : 'التنبيهات الصوتية',
              payload:'prayer', maxDelay: group == 'post_adhan'
                  ? Duration(minutes: iqamaDelay - 5) : const Duration(minutes:2)),
              if (group != 'post_adhan') 'soundAsset': group == 'approach' ? (fridayApproach ? 'jumma' : sounds[key]!) : 'Iqama',
              if (group == 'post_adhan') 'maxDelayMs': Duration(minutes: iqamaDelay - 5).inMilliseconds,
              if (group != 'approach') 'countUpFromMillis': prayerAt.millisecondsSinceEpoch,
              if (group != 'approach') 'countUntilMillis': prayerAt.add(Duration(minutes: iqamaDelay)).millisecondsSinceEpoch,
              if (group == 'iqama') 'counterTitle': 'من الأذان إلى إقامة صلاة ${names[key]}',
              if (group == 'iqama') 'counterBody': 'مضى من أذان ${names[key]}، الإقامة بعد $iqamaDelay دقيقة',
              // Approach reminders show a live countdown to the adhan time.
              if (group == 'approach') 'countdownToMillis': prayerAt.millisecondsSinceEpoch});
          }
        }
      }
      await TimedReminders.replace(group, events);
    }
    if (prefs.getBool('notify_approach_enabled') == true || prefs.getBool('notify_iqama_enabled') == true) {
      final due = now.add(const Duration(days:5)).millisecondsSinceEpoch;
      final old = prefs.getInt('notify_schedule_refresh_due_ms') ?? 0;
      if (old <= now.millisecondsSinceEpoch || due < old) await prefs.setInt('notify_schedule_refresh_due_ms',due);
    }
  }

  Future<void> _schedulePrayerContentOnly(
    double latitude,
    double longitude,
    SharedPreferences prefs,
  ) async {
    // Reflect manual prayer-time and iqama changes in the native quiet-window guard.
    await _prayerQuietWindows(prefs);
    await _scheduleSpokenPrayerAlerts(latitude, longitude, prefs);
    // The old plugin IDs are never used by the native prayer/adhan queues.
    // Migrating them once avoids 270 unnecessary platform-channel calls on
    // every location update or background schedule renewal.
    if (!Platform.isAndroid ||
        !(prefs.getBool('qoout_legacy_prayer_alerts_cleared_v1') ?? false)) {
      await Future.wait([
        _cancelRange(10000, 10199),
        _cancelRange(11000, 11069),
      ]);
      if (Platform.isAndroid) {
        await prefs.setBool('qoout_legacy_prayer_alerts_cleared_v1', true);
      }
    }
    // Legacy standalone hadith reminders are replaced by approach notifications.
    await TimedReminders.replace('prayer', []);
  }

  Future<void> saveAndSchedule({
    required bool morningEnabled,
    required int morningHour,
    required int morningMinute,
    required bool eveningEnabled,
    required int eveningHour,
    required int eveningMinute,
    required int prayerLeadMinutes,
    required bool salawatEnabled,
    required int activeStartHour,
    required int activeStartMinute,
    required int activeEndHour,
    required int activeEndMinute,
    required int morningIntervalMinutes,
    required int eveningIntervalMinutes,
    required int salawatIntervalMinutes,
    bool prePrayerHadithEnabled = false,
    bool fridayKahfEnabled = false,
    int fridayKahfHour = 9,
    int fridayKahfMinute = 0,
  }) async {
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('notify_morning_enabled', morningEnabled);
    await prefs.setInt('notify_morning_hour', morningHour);
    await prefs.setInt('notify_morning_minute', morningMinute);
    await prefs.setInt(
        'notify_morning_interval_minutes', morningIntervalMinutes);
    await prefs.setBool('notify_evening_enabled', eveningEnabled);
    await prefs.setInt('notify_evening_hour', eveningHour);
    await prefs.setInt('notify_evening_minute', eveningMinute);
    await prefs.setInt(
        'notify_evening_interval_minutes', eveningIntervalMinutes);
    await prefs.setInt('notify_prayer_lead_minutes', prayerLeadMinutes);
    await prefs.setBool('notify_salawat_enabled', salawatEnabled);
    await prefs.setInt('notify_window_start_hour', activeStartHour);
    await prefs.setInt('notify_window_start_minute', activeStartMinute);
    await prefs.setInt('notify_window_end_hour', activeEndHour);
    await prefs.setInt('notify_window_end_minute', activeEndMinute);
    await prefs.setInt(
        'notify_salawat_interval_minutes', salawatIntervalMinutes);
    await prefs.setBool(
        'notify_pre_prayer_hadith_enabled', prePrayerHadithEnabled);
    await prefs.setBool('notify_friday_kahf_enabled', fridayKahfEnabled);
    await prefs.setInt('notify_friday_kahf_hour', fridayKahfHour);
    await prefs.setInt('notify_friday_kahf_minute', fridayKahfMinute);
    await rescheduleSavedSettings();
  }

  Future<void> schedulePrayerReminders(double latitude, double longitude,
      {int? leadMinutes}) async {
    await _serializeSchedule(() => _schedulePrayerReminders(latitude, longitude,
        leadMinutes: leadMinutes));
  }

  Future<void> _schedulePrayerReminders(
    double latitude,
    double longitude, {
    int? leadMinutes,
  }) async {
    await initialize();
    final prefs = await QoootPrefs.instance();
    // Legacy plugin notifications are cleared once below in
    // _schedulePrayerContentOnly; current notifications use native alarms.

    // Adhan runs through its dedicated Android audio service. Hadith reminders
    // are scheduled independently and never contain a dua-before-prayer item.
    await _scheduleAdhanAlerts(latitude, longitude, prefs,
        cancelExisting: false);
    if (leadMinutes != null) {
      await prefs.setInt('notify_prayer_lead_minutes', leadMinutes);
    }
    await _schedulePrayerContentOnly(latitude, longitude, prefs);
    await _scheduleWindowedReminders(prefs, rebuildAll: true);
    await FloatingAdhkarService.rebuildUnderLease();
  }

  Future<void> _scheduleAdhanAlerts(
    double latitude,
    double longitude,
    SharedPreferences prefs, {
    bool cancelExisting = true,
  }) async {
    const firstId = 310000;
    const lastId = 310179;
    if (cancelExisting && !Platform.isAndroid) {
      await _cancelRange(firstId, lastId);
    }

    const prayers = <({String key, String ar, String en})>[
      (key: 'fajr', ar: 'الفجر', en: 'Fajr'),
      (key: 'dhuhr', ar: 'الظهر', en: 'Dhuhr'),
      (key: 'asr', ar: 'العصر', en: 'Asr'),
      (key: 'maghrib', ar: 'المغرب', en: 'Maghrib'),
      (key: 'isha', ar: 'العشاء', en: 'Isha'),
    ];

    final coords = Coordinates(latitude, longitude);
    final params = CalculationMethod.egyptian.getParameters()
      ..madhab = Madhab.shafi;
    final now = tz.TZDateTime.now(tz.local);
    final offsets = PrayerTimeAdjustments.read(prefs);
    final systemNotificationJobs = <Future<void>>[];
    final nativeAdhanAlarms = <Map<String, Object>>[];

    // Native code registers seven days and retains the remaining predictions on disk.
    for (var day = -1; day <= (Platform.isAndroid ? 14 : 7); day++) {
      final date = DateTime(now.year, now.month, now.day + day);
      final times = PrayerTimes(coords, DateComponents.from(date), params);
      final prayerTimes = <String, DateTime>{
        'fajr': PrayerTimeAdjustments.apply(times.fajr, 'fajr', offsets),
        'dhuhr': PrayerTimeAdjustments.apply(times.dhuhr, 'dhuhr', offsets),
        'asr': PrayerTimeAdjustments.apply(times.asr, 'asr', offsets),
        'maghrib':
            PrayerTimeAdjustments.apply(times.maghrib, 'maghrib', offsets),
        'isha': PrayerTimeAdjustments.apply(times.isha, 'isha', offsets),
      };

      for (var index = 0; index < prayers.length; index++) {
        final prayer = prayers[index];
        var mode = prefs.getString('azan_mode_${prayer.key}') ?? 'off';
        if (mode == 'auto') mode = 'adhan';
        if (mode == 'off') continue;

        final when = tz.TZDateTime.from(prayerTimes[prayer.key]!, tz.local);
        if (!when.isAfter(Platform.isAndroid ? now.subtract(const Duration(minutes: 30)) : now) || when.isAfter(now.add(Duration(days: Platform.isAndroid ? 14 : 7)))) continue;
        final id = firstId + reminderDaySlot(date) * 5 + index;

        if (Platform.isAndroid) {
          final voice = mode == 'system'
              ? AdhanVoiceCatalog.systemNotification
              : AdhanVoiceCatalog.resolveForPrayer(
                  prayer.key,
                  prefs.getString('azan_voice_${prayer.key}'),
                );
          nativeAdhanAlarms.add({
            'id': id,
            'atMillis': when.millisecondsSinceEpoch,
            'voice': voice,
            'prayer': prayer.ar,
          });
          continue;
        }

        final channelId = 'qoout_prayer_system_${prayer.key}';
        final channelName = 'تنبيه صلاة ${prayer.ar}';
        final androidDetails = AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'تنبيه بصوت إشعارات الهاتف لصلاة ${prayer.ar}',
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          timeoutAfter: notificationLifetimeMs,
          icon: '@drawable/ic_stat_qoout',
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
        );
        systemNotificationJobs.add(plugin.zonedSchedule(
          id,
          'حان وقت صلاة ${prayer.ar}',
          'حان الآن وقت صلاة ${prayer.ar}.',
          when,
          NotificationDetails(
              android: androidDetails, iOS: const DarwinNotificationDetails()),
          androidScheduleMode: _scheduleMode,
          payload: 'prayer',
        ));
      }
    }

    if (Platform.isAndroid) {
      await AdhanAudioService.scheduleAlarms(nativeAdhanAlarms);
    }
    await Future.wait(systemNotificationJobs);
    await prefs.setInt('adhan_playback_backend_version', 2);
    final currentDue = prefs.getInt('notify_schedule_refresh_due_ms') ?? 0;
    final adhanDue =
        DateTime.now().add(Duration(hours: Platform.isAndroid ? 48 : 12)).millisecondsSinceEpoch;
    if (currentDue == 0 || adhanDue < currentDue) {
      await prefs.setInt('notify_schedule_refresh_due_ms', adhanDue);
    }
  }

  Future<void> rescheduleSavedSettingsIfNeeded({bool force = false}) =>
      _serializeSchedule(
          () => _rescheduleSavedSettingsIfNeededInternal(force: force));

  Future<void> _rescheduleSavedSettingsIfNeededInternal(
      {required bool force}) async {
    await initialize();
    await _refreshLocalTimezone();
    await refreshExactAlarmPermission();
    final prefs = await QoootPrefs.instance();
    await PrayerTimeAdjustments.load(prefs);
    // Upgrade default-on reminder types without overwriting any saved false.
    // The first-run defaults page does not run again for existing installs.
    for (final key in const [
      'notify_approach_enabled',
      'notify_iqama_enabled',
      'notify_pre_prayer_hadith_enabled',
      'notify_floating_adhkar_enabled',
    ]) {
      if (!prefs.containsKey(key)) await prefs.setBool(key, true);
    }
    var migratedVoicePreference = false;
    for (final prayer in const ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
      final key = 'azan_voice_$prayer';
      final stored = prefs.getString(key);
      final resolved = AdhanVoiceCatalog.resolveForPrayer(prayer, stored);
      if (stored != resolved) {
        await prefs.setString(key, resolved);
        migratedVoicePreference = true;
      }
    }
    if (migratedVoicePreference) {
      // Force the rolling native alarm queue to be rebuilt with current resource IDs.
      await prefs.setInt('adhan_playback_backend_version', 0);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final refreshDue = prefs.getInt('notify_schedule_refresh_due_ms') ?? 0;
    final schedulerSchemaVersion =
        prefs.getInt('notify_scheduler_schema_version') ?? 1;
    final routePayloadSchemaVersion =
        prefs.getInt('notify_route_payload_schema_version') ?? 0;
    final adhanBackendVersion =
        prefs.getInt('adhan_playback_backend_version') ?? 0;
    if (!force &&
        schedulerSchemaVersion >= _schedulerVersion &&
        adhanBackendVersion >= 2 &&
        routePayloadSchemaVersion >= 1 &&
        refreshDue > now &&
        prefs.getString('notify_schedule_timezone_v5') ==
            _timezoneFingerprint &&
        prefs.getBool('notify_schedule_exact_v5') == _exactAllowed) {
      return;
    }

    // Fresh installs that have never configured reminders do not need the
    // notification plugin or a large batch of no-op cancel calls at startup.
    const reminderKeys = <String>[
      'notify_approach_enabled',
      'notify_iqama_enabled',
      'notify_morning_enabled',
      'notify_evening_enabled',
      'notify_friday_kahf_enabled',
      KhatmaStore.stateKey,
      'notify_prayer_enabled', // legacy key: trigger cleanup of old adhan alerts
      'notify_pre_prayer_hadith_enabled',
      'notify_salawat_enabled',
      'notify_salawat_scheduled_ids',
      'notify_windowed_scheduled_ids',
      'notify_window_start_hour',
      'azan_mode_fajr',
      'azan_mode_dhuhr',
      'azan_mode_asr',
      'azan_mode_maghrib',
      'azan_mode_isha',
      'prayer_offset_fajr',
    ];
    final hasSavedReminderSettings = reminderKeys.any(prefs.containsKey);
    if (!force && refreshDue == 0 && !hasSavedReminderSettings) {
      await prefs.setInt('notify_scheduler_schema_version', _schedulerVersion);
      await prefs.setString(
          'notify_schedule_timezone_v5', _timezoneFingerprint);
      await prefs.setBool('notify_schedule_exact_v5', _exactAllowed);
      await prefs.setInt('notify_route_payload_schema_version', 1);
      await prefs.setInt('adhan_playback_backend_version', 2);
      await prefs.setInt(
        'notify_schedule_refresh_due_ms',
        DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
      );
      return;
    }

    await _rescheduleSavedSettingsInternal();
  }

  Future<void> rescheduleSavedSettings() =>
      _serializeSchedule(_rescheduleSavedSettingsInternal);

  Future<void> _rescheduleSavedSettingsInternal() async {
    await initialize();
    await _refreshLocalTimezone();
    await refreshExactAlarmPermission();
    final prefs = await QoootPrefs.instance();
    await PrayerTimeAdjustments.load(prefs);

    await prefs.remove('notify_schedule_refresh_due_ms');
    // Rebuild scheduled reminders without deleting active media notifications
    // (in particular audio_service's Quran notification / lock-screen session).
    // This remains one native call instead of thousands of per-ID cancellations.
    if (!Platform.isAndroid ||
        (prefs.getInt('notify_scheduler_schema_version') ?? 0) <
            14) {
      await plugin
          .cancelAllPendingNotifications(); // One-time legacy migration.
    }
    if (Platform.isAndroid) {
      await _reminderChannel.invokeMethod<void>('ensureScheduleRefresh');
    }

    final lat = prefs.getDouble('prayer_latitude');
    final lon = prefs.getDouble('prayer_longitude');
    if (lat != null && lon != null) {
      await _scheduleAdhanAlerts(lat, lon, prefs, cancelExisting: false);
      await _schedulePrayerContentOnly(lat, lon, prefs);
    } else if (Platform.isAndroid) {
      await AdhanAudioService.scheduleAlarms([]);
      await TimedReminders.replace('prayer', []);
      await TimedReminders.replace('approach', []);
      await TimedReminders.replace('iqama', []);
      await TimedReminders.replace('post_adhan', []);
    }

    await _scheduleWindowedReminders(prefs, rebuildAll: true);
    await _scheduleFridayKahf(prefs);
    await _scheduleKhatmaReminder(prefs);

    await FloatingAdhkarService.rebuildUnderLease();
    await prefs.setInt('notify_scheduler_schema_version', _schedulerVersion);
    await prefs.setString('notify_schedule_timezone_v5', _timezoneFingerprint);
    await prefs.setBool('notify_schedule_exact_v5', _exactAllowed);
    await prefs.setInt('notify_route_payload_schema_version', 1);
    await prefs.setInt('adhan_playback_backend_version', 2);
    final currentDue = prefs.getInt('notify_schedule_refresh_due_ms') ?? 0;
    final adhanDue =
        DateTime.now().add(Duration(hours: Platform.isAndroid ? 48 : 12)).millisecondsSinceEpoch;
    if (currentDue == 0 || adhanDue < currentDue) {
      await prefs.setInt('notify_schedule_refresh_due_ms', adhanDue);
    }
  }
}
