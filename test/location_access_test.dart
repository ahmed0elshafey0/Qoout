import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoout/location_access.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  tearDown(() =>
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  test('GPS already enabled does not open settings', () async {
    final calls = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      return true;
    });
    expect(await ensureDeviceLocationEnabled(), isTrue);
    expect(calls, ['isLocationServiceEnabled']);
  });
  test('automatic checks never open a system screen', () async {
    final calls = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      return false;
    });
    expect(await ensureDeviceLocationEnabled(openSettings: false), isFalse);
    expect(calls, ['isLocationServiceEnabled']);
  });
  for (final enableOnReturn in [true, false]) {
    test('system GPS settings and return: enabled=$enableOnReturn', () async {
      var service = false, opened = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (c) async {
        if (c.method == 'isLocationServiceEnabled') return service;
        if (c.method == 'openLocationSettings') {
          opened++;
          binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
          service = enableOnReturn;
          binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          return true;
        }
        return null;
      });
      expect(await ensureDeviceLocationEnabled(), enableOnReturn);
      expect(opened, 1);
    });
  }
}
