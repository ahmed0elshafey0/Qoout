import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'qoout_prefs.dart';

/// Per-formula counts and the aggregate are saved in one atomic snapshot.
/// Unattributed counts from v1 remain in the total; they are never discarded.
class TasbihCounterStore extends ChangeNotifier {
  TasbihCounterStore({Future<SharedPreferences> Function()? preferences})
      : _preferences = preferences ?? QoootPrefs.instance;
  static final TasbihCounterStore instance = TasbihCounterStore();
  static const String totalKey = 'qoout_tasabih_total_v1';
  static const String stateKey = 'qoout_tasabih_counters_v2';
  final Future<SharedPreferences> Function() _preferences;
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();
  SharedPreferences? _prefs;
  BigInt _legacy = BigInt.zero;
  final Map<String, BigInt> _counts = {};
  BigInt get total => _counts.values.fold(_legacy, (sum, value) => sum + value);
  BigInt totalFor(String entryId) => _counts[entryId] ?? BigInt.zero;
  Future<void> load() => _loading ??= Future<void>.microtask(_load);
  static BigInt _number(Object? value) {
    final parsed = BigInt.tryParse(value?.toString() ?? '0');
    return parsed != null && !parsed.isNegative ? parsed : BigInt.zero;
  }
  Future<void> _load() async {
    try {
      final prefs = await _preferences();
      final raw = prefs.getString(stateKey);
      _counts.clear();
      if (raw == null) {
        _legacy = _number(prefs.getString(totalKey));
      } else {
        final json = jsonDecode(raw);
        if (json is! Map || json['version'] != 2 || json['counts'] is! Map) {
          throw const FormatException('Invalid saved Tasabih counters.');
        }
        _legacy = _number(json['legacy']);
        for (final entry in (json['counts'] as Map).entries) {
          _counts[entry.key.toString()] = _number(entry.value);
        }
      }
      _prefs = prefs;
      notifyListeners();
    } catch (_) { _loading = null; rethrow; }
  }
  Future<void> increment(String entryId) async {
    if (entryId.isEmpty) throw ArgumentError.value(entryId, 'entryId');
    await load();
    _counts[entryId] = totalFor(entryId) + BigInt.one;
    notifyListeners();
    await _persist();
  }
  Future<void> resetEntry(String entryId) async {
    await load();
    _counts.remove(entryId);
    notifyListeners();
    await _persist();
  }
  Future<void> resetTotal() async {
    await load();
    _counts.clear(); _legacy = BigInt.zero;
    notifyListeners();
    await _persist();
  }
  Future<void> _persist() {
    final snapshot = jsonEncode({'version': 2, 'legacy': _legacy.toString(),
      'counts': _counts.map((key, value) => MapEntry(key, value.toString()))});
    final operation = _writes.catchError((Object _) {}).then((_) async {
      if (!await _prefs!.setString(stateKey, snapshot)) throw StateError('Could not save Tasabih counters.');
    });
    _writes = operation;
    return operation;
  }
}
