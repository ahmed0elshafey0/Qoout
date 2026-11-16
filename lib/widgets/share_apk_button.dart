import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_localizations.dart';
import '../app_palette.dart';

class ShareApkButton extends StatefulWidget {
  const ShareApkButton({super.key});
  @override
  State<ShareApkButton> createState() => _ShareApkButtonState();
}

class _ShareApkButtonState extends State<ShareApkButton> {
  bool busy = false;
  Future<void> share() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await const MethodChannel(
        'com.qoout/share',
      ).invokeMethod<void>('shareApk');
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PlatformException && error.message != null
                  ? error.message!
                  : tr('تعذرت مشاركة التطبيق', 'Unable to share the app'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appPalette,
    builder: (context, _) => IconButton(
      tooltip: tr('مشاركة التطبيق كملف APK', 'Share app APK'),
      onPressed: busy ? null : share,
      icon: busy
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: appPalette.icon,
              ),
            )
          : Icon(Icons.share_rounded, color: appPalette.icon),
    ),
  );
}
