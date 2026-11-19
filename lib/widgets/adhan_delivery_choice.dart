import 'package:flutter/material.dart';
import '../app_localizations.dart';

class AdhanDeliveryChoice extends StatelessWidget {
  const AdhanDeliveryChoice({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: RadioGroup<String>(
          groupValue: value,
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Text(
                  tr('طريقة تشغيل الأذان', 'Adhan playback mode'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              RadioListTile<String>(
                key: const ValueKey('adhan_delivery_persistent'),
                value: 'persistent',
                selected: value == 'persistent',
                activeColor: colors.primary,
                title: Text(tr('تشغيل مستمر', 'Continuous playback')),
                subtitle: Text(
                  tr(
                    'صوت الميديا؛ يستمر حتى في الصامت ولا يوقفه إلا زر «إيقاف»',
                    'Media volume; keeps playing on silent and only stops with "Stop"',
                  ),
                ),
              ),
              RadioListTile<String>(
                key: const ValueKey('adhan_delivery_notification'),
                value: 'notification',
                selected: value == 'notification',
                activeColor: colors.primary,
                title: Text(tr('إشعار صوتي طويل', 'Long audio notification')),
                subtitle: Text(
                  tr(
                    'يمكن كتمه بزر مستوى الصوت',
                    'Can be silenced with the volume button',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
