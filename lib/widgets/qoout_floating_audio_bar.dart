import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import 'package:qcf_quran/qcf_quran.dart';

import '../app_localizations.dart';
import '../app_palette.dart';
import '../qoout_svg_icons.dart';
import '../quran/audio/audio_engine.dart';
import '../radio/radio_catalog.dart';
import 'qoout_mini_audio_wave.dart';

/// Compact, app-wide audio control, displayed only while an audio session
/// exists (including paused sessions). Uses the very same AudioService player
/// as the Mushaf and MP3Quran live radio; never starts a second player.
class QooutFloatingAudioBar extends StatelessWidget {
  const QooutFloatingAudioBar({
    super.key,
    required this.onOpenQuran,
    required this.onOpenRadio,
  });

  final VoidCallback onOpenQuran;
  final ValueChanged<IslamicRadioStation> onOpenRadio;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: QuranAudioController.instance,
        builder: (context, _) {
          final audio = QuranAudioController.instance;
          final isRadio = audio.radioActive;
          final verse = audio.current;
          if (!isRadio && (!audio.active || verse == null)) {
            return const SizedBox.shrink();
          }
          final stationName = audio.radioStationName;
          final stationUrl = audio.radioStreamUrl;
          if (isRadio && (stationName == null || stationUrl == null)) {
            return const SizedBox.shrink();
          }

          final accent = appPalette.icon;
          final scheme = Theme.of(context).colorScheme;
          final title = isRadio
              ? stationName!
              : '${isEnglish ? 'Surah' : 'سورة'} '
                  '${isEnglish ? getSurahNameEnglish(verse!.surah) : getSurahNameArabic(verse!.surah)}';
          final subtitle = audio.loading
              ? (isEnglish ? 'Loading…' : 'جارِ التحميل…')
              : isRadio
                  ? (audio.playing
                      ? (isEnglish ? 'Live radio' : 'بث مباشر')
                      : (isEnglish ? 'Radio paused' : 'الإِذاعة متوقفة مؤقتًا'))
                  : audio.mukhtasar
                      ? (isEnglish ? 'Audio Mukhtasar' : 'المختصر الصوتي')
                      : audio.reciter.label;

          void openSource() {
            if (isRadio) {
              onOpenRadio(IslamicRadioStation(-1, stationName!, stationUrl!));
            } else {
              onOpenQuran();
            }
          }

          void togglePlayback() {
            if (isRadio) {
              audio.toggleRadio();
            } else if (verse != null) {
              audio.toggle(verse);
            }
          }

          // Never let this control consume its parent's full height. In a
          // floating Stack it occupies only its 58 px pill; surrounding
          // content remains visible and receives pointer events normally.
          return SizedBox(
            key: const ValueKey('global-audio-floating-pill'),
            height: 58,
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 2 / 3,
                child: Material(
                  key: const ValueKey('global-audio-pill-surface'),
                  color: scheme.surface,
                  elevation: 8,
                  shadowColor: Colors.black.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: accent.withValues(alpha: .28),
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SizedBox(
                      height: 58,
                      child: Row(
                        // Always keep the full-stop action at the physical
                        // left edge, including when the app uses English.
                        textDirection: TextDirection.rtl,
                        children: [
                          Expanded(
                            child: InkWell(
                              key: const ValueKey('global-audio-open'),
                              onTap: openSource,
                              child: Padding(
                                // Audio information stays against the physical right
                                // edge, even when the app language is English.
                                padding: const EdgeInsets.fromLTRB(7, 7, 12, 7),
                                child: Row(
                                  textDirection: TextDirection.rtl,
                                  children: [
                                    if (isRadio)
                                      Icon(Icons.radio_rounded, size: 19, color: accent)
                                    else
                                      QooutAyahIcon(size: 19, color: accent),
                                    const SizedBox(width: 6),
                                    Expanded(child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          title,
                                          textAlign: TextAlign.right,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                        Text(
                                          subtitle,
                                          textAlign: TextAlign.right,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: scheme.onSurfaceVariant,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    )),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                          QooutMiniAudioWave(
                            playing: audio.playing && !audio.loading && audio.error == null,
                            color: accent,
                          ),
                          const SizedBox(width: 2),
                          // Fixed-size controls with *no IconButton default
                          // minimum width or invisible padding between them.
                          // Visible glyph edges are about 2 logical pixels
                          // apart: (24-22)/2 + (32-30)/2 = 2 px.
                          audio.loading
                              ? const SizedBox(
                                  width: 32,
                                  height: 42,
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                                )
                              : Tooltip(
                                  message: audio.playing
                                      ? (isEnglish ? 'Pause' : 'إيقاف مؤقت')
                                      : (isEnglish ? 'Play' : 'تشغيل'),
                                  child: SizedBox(
                                    key: const ValueKey('global-audio-toggle'),
                                    width: 32,
                                    height: 42,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(18),
                                      onTap: togglePlayback,
                                      child: Center(
                                        child: Icon(
                                          audio.playing
                                              ? Icons.pause_circle_filled_rounded
                                              : Icons.play_circle_fill_rounded,
                                          color: accent,
                                          size: 30,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                          // Zero gap between the hit areas; the 2 px visual
                          // separation comes solely from the glyph insets.
                          const SizedBox(
                            key: ValueKey('audio-play-close-gap'),
                            width: 0,
                          ),
                          Tooltip(
                            message: isEnglish
                                ? 'Stop audio and close player'
                                : 'إيقاف الصوت وإغلاق الشريط',
                            child: SizedBox(
                              key: const ValueKey('global-audio-stop'),
                              width: 24,
                              height: 42,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                // The shared AudioService close() stops both
                                // Quran and radio and removes media controls.
                                onTap: () => audio.close(),
                                child: Center(
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 22,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // RTL Row: the *last* child sits at the physical
                          // left edge. Reserve 5 logical px here so both
                          // close + play/pause move right together without
                          // introducing a gap between the two touch targets.
                          const SizedBox(
                            key: ValueKey('global-audio-left-inset'),
                            width: 5,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
