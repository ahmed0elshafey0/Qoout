import 'dart:io';
import 'dart:ui' as ui;
import '../../app_palette.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

class QuranMediaNotifications {
  static const channel = MethodChannel('com.qoout/background');
  static Future<bool> enabled({bool requestPermission = false}) async {
    if (!Platform.isAndroid) return true;
    try {
      if (requestPermission) {
        final android = FlutterLocalNotificationsPlugin()
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (await android?.areNotificationsEnabled() == false) {
          await android?.requestNotificationsPermission();
        }
      }
      return await channel.invokeMethod<bool>(
            'quranMediaNotificationsEnabled',
          ) ??
          true;
    } on MissingPluginException {
      return true;
    }
  }

  static Future<void> openSettings() =>
      channel.invokeMethod<void>('openQuranNotificationSettings');

  static final _artworks = <int, Future<Uri?>>{};
  static Future<Uri?> artwork() {
    final color = appPalette.dark ? appPalette.brand : appPalette.icon;
    return _artworks.putIfAbsent(
      color.toARGB32(),
      () => _gradientArtwork(color),
    );
  }

  static Future<Uri?> _gradientArtwork(ui.Color color) async {
    ui.Picture? picture;
    ui.Image? image;
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File(
        '${dir.path}/quran_media_gradient_v1_${color.toARGB32().toRadixString(16)}.png',
      );
      if (!await file.exists()) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 256, 256),
          ui.Paint()
            ..shader = ui.Gradient.linear(
              const ui.Offset(0, 0),
              const ui.Offset(256, 256),
              [
                ui.Color.lerp(color, const ui.Color(0xFFFFFFFF), .18)!,
                color,
                ui.Color.lerp(color, const ui.Color(0xFF000000), .6)!,
              ],
              [0, .4, 1],
            ),
        );
        picture = recorder.endRecording();
        image = await picture.toImage(256, 256);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) return null;
        await file.writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          flush: true,
        );
      }
      return file.uri;
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      picture?.dispose();
    }
  }
}
