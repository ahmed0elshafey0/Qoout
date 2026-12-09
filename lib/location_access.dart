import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

/// Open the actual system location screen only after a user action. Continue
/// the pending location request when they return with GPS enabled.
Future<bool> ensureDeviceLocationEnabled({bool openSettings = true}) async {
  if (await Geolocator.isLocationServiceEnabled()) return true;
  if (!openSettings) return false;
  final observer = _LocationSettingsReturn();
  WidgetsBinding.instance.addObserver(observer);
  try {
    final opened = await Geolocator.openLocationSettings();
    if (!opened) return false;
    await observer.returned.future
        .timeout(const Duration(minutes: 2), onTimeout: () {});
    return await Geolocator.isLocationServiceEnabled();
  } finally {
    WidgetsBinding.instance.removeObserver(observer);
  }
}

class _LocationSettingsReturn extends WidgetsBindingObserver {
  final returned = Completer<void>();
  bool _left = false;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _left = true;
    if (_left && state == AppLifecycleState.resumed && !returned.isCompleted) {
      returned.complete();
    }
  }
}
