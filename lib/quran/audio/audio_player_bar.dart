import '../../qoout_svg_icons.dart';
import 'package:flutter/material.dart' hide Text;
import '../../qoout_numerals.dart';

import '../../app_localizations.dart';
import '../reader_palette.dart';
import 'audio_engine.dart';
import 'audio_models.dart';
import 'audio_pages.dart';

class QuranAudioPlayerBar extends StatelessWidget {
  const QuranAudioPlayerBar({
    super.key,
    required this.palette,
    required this.pageStart,
  });
  final QuranReaderPalette palette;
  final AudioVerse pageStart;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: QuranAudioController.instance,
    builder: (context, _) {
      final c = QuranAudioController.instance, p = palette;
      return Directionality(
        textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
        child: Material(
          color: p.toolbar,
          elevation: 6,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (c.active) const SizedBox(width: 40),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => QuranRecitersPage(palette: p, pageStart: pageStart),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          child: Row(
                            children: [
                              QooutIslamIcon(
                                c.mukhtasar ? 'listening' : 'qari',
                                color: p.accent,
                                size: 20,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  c.mukhtasar ? tr('المختصر الصوتي', 'Audio Mukhtasar') : c.reciter.label,
                                  textAlign: c.active
                                      ? TextAlign.center
                                      : TextAlign.start,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.expand_more,
                                color: p.accent,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (c.active)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: tr('إغلاق المشغل', 'Close player'),
                        onPressed: c.close,
                        icon: Icon(Icons.close, color: p.muted),
                      )
                    else
                      IconButton(
                        tooltip: tr(
                          'تشغيل من أول آية في الصفحة',
                          'Play from first ayah on page',
                        ),
                        onPressed: () => c.toggle(pageStart),
                        icon: Icon(
                          Icons.play_arrow_rounded,
                          color: p.accent,
                          size: 36,
                        ),
                      ),
                  ],
                ),
                if (!c.active && c.error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      c.error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, fontSize: 11),
                    ),
                  ),
                if (c.active) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconButton(
                        tooltip: c.mukhtasarWholeSurah
                            ? tr('رجوع ١٥ ثانية', 'Back 15 seconds')
                            : tr('الآية السابقة', 'Previous ayah'),
                        onPressed: c.loading ? null : c.previous,
                        icon: Icon(
                          Icons.skip_next_rounded,
                          color: c.loading ? p.muted : p.accent,
                        ),
                      ),
                      IconButton(
                        tooltip: c.playing
                            ? tr('إيقاف مؤقت', 'Pause')
                            : tr('تشغيل', 'Play'),
                        onPressed: () => c.toggle(pageStart),
                        icon: Icon(
                          c.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: p.accent,
                          size: 38,
                        ),
                      ),
                      IconButton(
                        tooltip: c.mukhtasarWholeSurah
                            ? tr('تقديم ١٥ ثانية', 'Forward 15 seconds')
                            : tr('الآية التالية', 'Next ayah'),
                        onPressed: c.loading ? null : c.next,
                        icon: Icon(
                          Icons.skip_previous_rounded,
                          color: c.loading ? p.muted : p.accent,
                        ),
                      ),
                      IconButton(
                        tooltip: tr('إعدادات التلاوة', 'Recitation settings'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => QuranRecitationSettingsPage(
                              palette: p,
                              initial: pageStart,
                            ),
                          ),
                        ),
                        icon: Icon(Icons.more_horiz, color: p.accent),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    child: Text(
                      c.error ??
                          (c.loading
                              ? _downloadLabel(c)
                              : c.mukhtasarWholeSurah
                              ? tr('محفوظة دون إنترنت • بدون تتبع الآيات', 'Saved offline • no ayah tracking')
                              : '${audioVerseLabel(c.current!)}${!c.mukhtasar && c.repeatAyah ? ' • ${c.ayahPass}/${c.repeatAyahCount}' : ''}'),
                      textAlign: TextAlign.center,
                      maxLines: c.error != null ? 3 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 11),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(4),
                      color: p.accent,
                      backgroundColor: p.accent.withValues(alpha: .2),
                      value: c.loading
                          ? c.download?.progress
                          : c.playbackProgress,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  String _downloadLabel(QuranAudioController c) {
    final d = c.download;
    if (d == null) return c.mukhtasar ? tr('جاري تجهيز المختصر الصوتي', 'Preparing audio tafsir') : tr('جاري تجهيز التلاوة', 'Preparing recitation');
    final label = c.mukhtasar
        ? tr('جاري تحميل المختصر الصوتي للحفظ دون إنترنت', 'Downloading audio tafsir for offline playback')
        : d.state == 'waiting'
        ? tr('بانتظار الشبكة', 'Waiting for network')
        : tr('جاري تحميل السورة', 'Downloading surah');
    return d.progress == null
        ? label
        : '$label ${(d.progress! * 100).round()}%';
  }
}
