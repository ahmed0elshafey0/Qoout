import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('next prayer stays within flex layout and offers large-text time line', () {
    final source = File('lib/main_parts/home_widgets.dart').readAsStringSync();
    final start = source.indexOf('class _PrayerSummaryMetricState');
    final end = source.indexOf('class SectionHeading', start);
    final metric = source.substring(start, end);
    expect(metric.contains('Transform.translate('), isFalse);
    expect(metric.contains('LayoutBuilder('), isTrue);
    expect(metric.contains('FittedBox('), isTrue);
    expect(metric.contains('BoxFit.scaleDown'), isTrue);
    expect(metric.contains('maxLines: 2'), isTrue);
  });

  test('approach reminder includes Hijri date, prayer time, and hadith', () {
    final source = File('lib/notification_service.dart').readAsStringSync();
    expect(source.contains("final hijri = HijriCalendar.fromDate(date);"), isTrue);
    expect(source.contains("'${r'${names[key]}'}, ${r'$clock'}\\n${r'${_hadithForPrayer(index - 1, date)}'}'"), isTrue);
    expect(source.contains("'countdownToMillis': prayerAt.millisecondsSinceEpoch"), isTrue);
  });

  test('global floating audio controls keep close near play', () {
    final source = File('lib/widgets/qoout_floating_audio_bar.dart').readAsStringSync();
    expect(source.contains('width: 36, height: 42'), isTrue);
    expect(source.contains('width: 30,'), isTrue);
    expect(source.contains("ValueKey('global-audio-stop')"), isTrue);
  });
}
