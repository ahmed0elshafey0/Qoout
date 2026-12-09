import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import '../app_localizations.dart';

class AdhanDeliveryChoice extends StatelessWidget {
  const AdhanDeliveryChoice({
    super.key,
    required this.value,
    required this.onChanged,
    required this.bypassSilent,
    required this.onBypassSilentChanged,
  });
  final String value;
  final ValueChanged<String> onChanged;
  final bool bypassSilent;
  final ValueChanged<bool> onBypassSilentChanged;
  static const switchInset = 14.0;
  static const cardMargin = EdgeInsets.only(bottom: 11);
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: cardMargin,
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
                    'يستخدم مستوى صوت المنبّهات',
                    'Uses the alarm volume',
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
                    'يشغّله النظام كصوت إشعار',
                    'Plays through the system notification sound',
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 155),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: value == 'persistent'
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: switchInset,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr(
                                    'تخطي الوضع الصامت',
                                    'Play in silent mode',
                                  )),
                                  Text(
                                    tr(
                                      'يشغّل الأذان المستمر في وضع الصامت أو الاهتزاز باستخدام مستوى صوت المنبّهات.',
                                      'Plays continuous adhan in silent or vibrate mode at the alarm volume.',
                                    ),
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Semantics(
                              label: tr(
                                'تخطي الوضع الصامت',
                                'Play in silent mode',
                              ),
                              child: Switch.adaptive(
                                value: bypassSilent,
                                onChanged: onBypassSilentChanged,
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
