import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../qoout_prefs.dart';

class KhatmaWird {
  const KhatmaWird(this.number, this.firstPage, this.lastPage);
  final int number;
  final int firstPage;
  final int lastPage;
}

class KhatmaPlan {
  const KhatmaPlan({required this.days, required this.completedWards,
    required this.startedAt, this.reminderEnabled = false,
    this.reminderHour = 19, this.reminderMinute = 0})
      : assert(days >= 1 && days <= 604),
        assert(completedWards >= 0 && completedWards <= days),
        assert(reminderHour >= 0 && reminderHour <= 23),
        assert(reminderMinute >= 0 && reminderMinute <= 59);
  final int days;
  final int completedWards;
  final DateTime startedAt;
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;
  bool get isComplete => completedWards >= days;
  KhatmaWird wird(int index) {
    if (index < 0 || index >= days) throw RangeError.index(index, List.filled(days, 0));
    // Integer ceiling partitions all 604 pages exactly once, without gaps.
    return KhatmaWird(index + 1, (604 * index + days - 1) ~/ days + 1,
      (604 * (index + 1) + days - 1) ~/ days);
  }
  KhatmaWird get currentWird => wird(completedWards.clamp(0, days - 1).toInt());
  Map<String, Object> toJson() => {'days': days, 'completedWards': completedWards,
    'startedAt': '${startedAt.year.toString().padLeft(4, '0')}-${startedAt.month.toString().padLeft(2, '0')}-${startedAt.day.toString().padLeft(2, '0')}',
    'reminderEnabled': reminderEnabled, 'reminderHour': reminderHour, 'reminderMinute': reminderMinute};
  factory KhatmaPlan.fromJson(Map json) {
    final days = json['days']; final done = json['completedWards'];
    final date = DateTime.tryParse(json['startedAt']?.toString() ?? '');
    final hour = json['reminderHour'] ?? 19; final minute = json['reminderMinute'] ?? 0;
    if (days is! int || days < 1 || days > 604 || done is! int || done < 0 || done > days ||
        date == null || hour is! int || hour < 0 || hour > 23 || minute is! int || minute < 0 || minute > 59) {
      throw const FormatException('Invalid khatma plan');
    }
    return KhatmaPlan(days: days, completedWards: done, startedAt: date,
      reminderEnabled: json['reminderEnabled'] == true, reminderHour: hour, reminderMinute: minute);
  }
  KhatmaPlan copyWith({int? completedWards, bool? reminderEnabled, int? hour, int? minute}) => KhatmaPlan(
    days: days, completedWards: completedWards ?? this.completedWards, startedAt: startedAt,
    reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    reminderHour: hour ?? reminderHour, reminderMinute: minute ?? reminderMinute);
}

class KhatmaStore extends ChangeNotifier {
  KhatmaStore({Future<SharedPreferences> Function()? preferences}) : _preferences = preferences ?? QoootPrefs.instance;
  static const stateKey = 'qoout_khatma_plan_v1';
  static final instance = KhatmaStore();
  final Future<SharedPreferences> Function() _preferences;
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();
  SharedPreferences? _prefs;
  KhatmaPlan? _plan;
  int _completedKhatmas = 0;
  int _lastPage = 1;
  KhatmaPlan? get plan => _plan;
  int get completedKhatmas => _completedKhatmas;
  int get lastPage => _lastPage;
  static KhatmaPlan? planFromPreferences(SharedPreferences prefs) {
    final raw = prefs.getString(stateKey);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      return data is Map && data['plan'] is Map ? KhatmaPlan.fromJson(data['plan'] as Map) : null;
    } on FormatException { return null; }
  }
  Future<void> load() => _loading ??= Future<void>.microtask(() async {
    try {
      final prefs = await _preferences();
      _completedKhatmas = prefs.getInt('qoout_khatma_completed_count') ?? 0;
      _lastPage = (prefs.getInt('qoout_khatma_current_page') ?? 1).clamp(1, 604).toInt();
      final raw = prefs.getString(stateKey);
      if (raw != null) {
        final data = jsonDecode(raw);
        if (data is! Map || data['version'] != 1) throw const FormatException('Invalid khatma state');
        _plan = data['plan'] is Map ? KhatmaPlan.fromJson(data['plan'] as Map) : null;
        _completedKhatmas = (data['completedKhatmas'] as num?)?.toInt() ?? _completedKhatmas;
        _lastPage = ((data['lastPage'] as num?)?.toInt() ?? _lastPage).clamp(1, 604).toInt();
      }
      _prefs = prefs;
      notifyListeners();
    } catch (_) { _loading = null; rethrow; }
  });
  Future<void> start(int days) async {
    if (days < 1 || days > 604) throw ArgumentError.value(days, 'days');
    await load();
    final now = DateTime.now();
    _plan = KhatmaPlan(days: days, completedWards: 0, startedAt: DateTime(now.year, now.month, now.day),
      reminderHour: _plan?.reminderHour ?? 19, reminderMinute: _plan?.reminderMinute ?? 0);
    _lastPage = 1;
    notifyListeners(); await _persist();
  }
  Future<void> completeCurrentWird() async {
    await load();
    final old = _plan;
    if (old == null || old.isComplete) return;
    final next = old.copyWith(completedWards: old.completedWards + 1);
    if (next.isComplete) {
      _completedKhatmas++;
      _plan = next.copyWith(reminderEnabled: false); _lastPage = 1;
    } else { _plan = next; _lastPage = next.currentWird.firstPage; }
    notifyListeners(); await _persist();
  }
  Future<void> setReminder(bool enabled, {int? hour, int? minute}) async {
    await load(); final old = _plan;
    if (old == null || old.isComplete) return;
    if ((hour != null && (hour < 0 || hour > 23)) || (minute != null && (minute < 0 || minute > 59))) {
      throw ArgumentError('Invalid reminder time');
    }
    _plan = old.copyWith(reminderEnabled: enabled, hour: hour, minute: minute);
    notifyListeners(); await _persist();
  }
  Future<void> deletePlan() async {
    await load(); _plan = null;
    notifyListeners(); await _persist();
  }
  Future<void> _persist() {
    final snapshot = jsonEncode({'version': 1, 'plan': _plan?.toJson(),
      'completedKhatmas': _completedKhatmas, 'lastPage': _lastPage});
    final write = _writes.catchError((Object _) {}).then((_) async {
      if (!await _prefs!.setString(stateKey, snapshot)) throw StateError('Could not save khatma');
    });
    _writes = write; return write;
  }
}
