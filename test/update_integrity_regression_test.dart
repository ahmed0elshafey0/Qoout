import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.qoout/app_update');
  late Directory directory;
  late File file;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('qoout_integrity_');
    file = File('${directory.path}/partial.apk');
    await file.writeAsBytes([0x50, 0x4b, 0x03, 0x04, 1, 2]);
    SharedPreferences.setMockInitialValues({
      'qoout_update_download_manager_id': -84,
      'qoout_update_download_version_code': 166,
      'qoout_update_download_file_path': file.path,
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => {'status': 'NOT_FOUND'});
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });
  test('unknown download with ZIP prefix and no hash cannot become ready', () async {
    await expectLater(QooutUpdateService().getBackgroundDownloadSnapshot(),
        throwsFormatException);
  });
  test('unknown partial download fails the expected hash', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('qoout_download_expected_sha256', List.filled(64, 'a').join());
    await expectLater(QooutUpdateService().getBackgroundDownloadSnapshot(),
        throwsFormatException);
  });
}
