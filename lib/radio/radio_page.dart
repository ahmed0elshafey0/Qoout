import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../app_localizations.dart';
import '../app_palette.dart';
import '../quran/audio/audio_engine.dart';
import 'radio_catalog.dart';
import '../widgets/qoout_floating_audio_bar.dart';
import '../pages/quran_home_page.dart';

/// MP3Quran does not provide category metadata, so this landing page groups
/// stations by name and keeps an all-stations live section at the very top.
class IslamicRadioPage extends StatefulWidget {
  /// An optional catalogue future allows the screen to be tested without
  /// networking or starting the audio service on older Android devices.
  const IslamicRadioPage({super.key, this.stationsFuture});

  final Future<List<IslamicRadioStation>>? stationsFuture;

  @override
  State<IslamicRadioPage> createState() => _IslamicRadioPageState();
}

class _IslamicRadioPageState extends State<IslamicRadioPage> {
  late Future<List<IslamicRadioStation>> _stations;

  @override
  void initState() {
    super.initState();
    _stations = widget.stationsFuture ?? IslamicRadioCatalog.load();
  }

  void _refresh() => setState(() {
    _stations = IslamicRadioCatalog.load(refresh: true);
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEnglish ? 'Islamic radio' : 'الراديو الإسلامي'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: isEnglish ? 'Refresh stations' : 'تحديث الإذاعات',
            onPressed: _refresh,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          RefreshIndicator(
            onRefresh: () async {
              _refresh();
              try {
                await _stations;
              } catch (_) {
                // FutureBuilder will show the retry action.
              }
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEnglish ? 'Choose a radio section' : 'اختر قسم الإذاعات',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          isEnglish
                              ? 'Listen to radio stations over the internet'
                              : 'استمع إلى محطات الراديو عبر الانترنت',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
                // This standalone Cairo station remains available even when
                // MP3Quran's category catalogue is still loading or fails.
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverToBoxAdapter(
                    child: _EgyptianQuranRadioCard(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const RadioPlayerDetailsPage(
                            station: egyptianQuranRadioStation,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: FutureBuilder<List<IslamicRadioStation>>(
                    future: _stations,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 25),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return _RadioLoadError(onRetry: _refresh);
                      }
                      final stations = snapshot.data ?? const <IslamicRadioStation>[];
                      final categories = RadioCategory.values
                          .where((category) =>
                              stationsInRadioCategory(stations, category).isNotEmpty)
                          .toList();
                      // Only four category tiles; shrinkWrap allows a single
                      // scroll surface with the featured station above them.
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        child: GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 1,
                          ),
                          itemCount: categories.length,
                          itemBuilder: (context, index) {
                            final category = categories[index];
                            final count =
                                stationsInRadioCategory(stations, category).length;
                            return _RadioCategoryCard(
                              category: category,
                              count: count,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => RadioStationsPage(
                                    category: category,
                                    stations: stations,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 12,
            child: const RadioMiniPlayer(),
          ),
        ],
      ),
    );
  }
}

/// Primary Cairo station, separate from the four MP3Quran categories.
class _EgyptianQuranRadioCard extends StatelessWidget {
  const _EgyptianQuranRadioCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = appPalette.icon;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        key: const ValueKey('egyptian-quran-radio-featured'),
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            border: Border.all(color: accent.withValues(alpha: .26)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.radio_rounded, color: accent, size: 29),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEnglish
                          ? 'Egyptian Quran Radio — Cairo'
                          : 'إذاعة القرآن الكريم من القاهرة',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isEnglish ? 'Live from Cairo' : 'بث مباشر من القاهرة',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_left_rounded, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioCategoryCard extends StatelessWidget {
  const _RadioCategoryCard({
    required this.category,
    required this.count,
    required this.onTap,
  });

  final RadioCategory category;
  final int count;
  final VoidCallback onTap;

  IconData get _icon => switch (category) {
        RadioCategory.live => Icons.sensors_rounded,
        RadioCategory.quran => Icons.menu_book_rounded,
        RadioCategory.readers => Icons.record_voice_over_rounded,
        RadioCategory.knowledge => Icons.auto_stories_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final accent = appPalette.icon;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: .42)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 51,
                height: 51,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(_icon, color: accent, size: 29),
              ),
              const Spacer(),
              Text(
                isEnglish ? category.titleEn : category.titleAr,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 4),
              Text(
                isEnglish ? '$count stations' : '$count إذاعة',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A category has a search field and a list of its stations. Tapping a station
/// always opens its own player rather than starting playback in the list.
class RadioStationsPage extends StatefulWidget {
  const RadioStationsPage({
    super.key,
    required this.category,
    required this.stations,
  });

  final RadioCategory category;
  final List<IslamicRadioStation> stations;

  @override
  State<RadioStationsPage> createState() => _RadioStationsPageState();
}

class _RadioStationsPageState extends State<RadioStationsPage> {
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _search.removeListener(_rebuild);
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final audio = QuranAudioController.instance;
    final query = _search.text.toLowerCase().trim();
    final filtered = stationsInRadioCategory(widget.stations, widget.category)
        .where((station) => station.name.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(isEnglish ? widget.category.titleEn : widget.category.titleAr)),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: isEnglish ? 'Search stations' : 'ابحث عن إذاعة أو قارئ',
                  filled: true,
                  fillColor: colorScheme.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(child: Text(isEnglish ? 'No stations found' : 'لا توجد إذاعات مطابقة'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 96),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final station = filtered[index];
                        return AnimatedBuilder(
                          animation: audio,
                          builder: (context, _) {
                            final selected = audio.radioActive &&
                                audio.radioStreamUrl == station.url;
                            return Material(
                              color: colorScheme.surface,
                              borderRadius: BorderRadius.circular(17),
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(17),
                                  side: BorderSide(
                                    color: selected
                                        ? appPalette.icon.withValues(alpha: .5)
                                        : colorScheme.outlineVariant.withValues(alpha: .32),
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                leading: Icon(
                                  selected && audio.playing
                                      ? Icons.graphic_eq_rounded
                                      : Icons.radio_rounded,
                                  color: appPalette.icon,
                                ),
                                title: Text(
                                  station.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text(
                                  selected && audio.playing
                                      ? (isEnglish ? 'Playing now' : 'تعمل الآن')
                                      : (isEnglish ? 'Live radio' : 'إذاعة مباشرة'),
                                  style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12),
                                ),
                                trailing: Icon(Icons.chevron_left_rounded, color: appPalette.icon),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RadioPlayerDetailsPage(station: station),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 12,
            child: const RadioMiniPlayer(),
          ),
        ],
      ),
    );
  }
}

/// A compact overlay on the radio catalog: never a Scaffold.bottomNavigationBar.
class RadioMiniPlayer extends StatelessWidget {
  const RadioMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) => QooutFloatingAudioBar(
        onOpenQuran: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const QuranHomePage()),
        ),
        onOpenRadio: (station) => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RadioPlayerDetailsPage(station: station),
          ),
        ),
      );
}

/// Full station player. Playback belongs to the app-wide controller and is not
/// stopped on navigation away, allowing lock-screen and background listening.
class RadioPlayerDetailsPage extends StatefulWidget {
  const RadioPlayerDetailsPage({super.key, required this.station});

  final IslamicRadioStation station;

  @override
  State<RadioPlayerDetailsPage> createState() => _RadioPlayerDetailsPageState();
}

class _RadioPlayerDetailsPageState extends State<RadioPlayerDetailsPage>
    with SingleTickerProviderStateMixin {
  final QuranAudioController _audio = QuranAudioController.instance;
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  );

  bool get _selected => _audio.radioActive &&
      _audio.radioStreamUrl == widget.station.url;
  bool get _isPlaying => _selected && _audio.playing &&
      !_audio.loading && _audio.error == null;

  @override
  void initState() {
    super.initState();
    _audio.addListener(_audioChanged);
    // Do not start a native media session during route construction. On some
    // Android 11/Oppo devices this races with navigation and may terminate
    // the process before the station's screen is visible. The user starts the
    // stream explicitly with the centre Play button; switching to an already
    // playing station keeps that existing playback uninterrupted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _audioChanged();
    });
  }

  void _audioChanged() {
    if (!mounted) return;
    if (_isPlaying) {
      if (!_wave.isAnimating) _wave.repeat();
    } else {
      _wave.stop();
    }
    setState(() {});
  }

  // Play and pause are separate controls; play never pauses an active stream.
  void _playOrResume() {
    if (_selected) {
      if (!_audio.playing) unawaited(_audio.toggleRadio());
    } else {
      unawaited(_audio.startRadio(
        name: widget.station.name,
        url: widget.station.url,
      ));
    }
  }

  void _pauseRadio() {
    if (_selected && _audio.playing) unawaited(_audio.toggleRadio());
  }

  void _adjustVolume(double amount) => unawaited(
        _audio.setRadioVolume(
          (_audio.radioVolume + amount).clamp(0.0, 1.0).toDouble(),
        ),
      );

  @override
  void dispose() {
    _audio.removeListener(_audioChanged);
    _wave.dispose();
    super.dispose();
  }

  // Embedded directly in the main player card, without an extra panel or border.
  Widget _volumeControls(Color accent, ColorScheme scheme) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.volume_up_rounded, color: accent, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(
                isEnglish ? 'Volume' : 'مستوى الصوت',
                style: const TextStyle(fontWeight: FontWeight.w700),
              )),
              Text(
                '${(_audio.radioVolume * 100).round()}%',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                key: const ValueKey('radio-volume-down'),
                onPressed: () => _adjustVolume(-.1),
                icon: Icon(Icons.remove_circle_outline_rounded, color: accent),
                tooltip: isEnglish ? 'Down 10%' : 'خفض ١٠٪',
              ),
              Expanded(child: Slider(
                key: const ValueKey('radio-volume-slider'),
                min: 0,
                max: 1,
                divisions: 20,
                activeColor: accent,
                value: _audio.radioVolume,
                onChanged: (value) => unawaited(_audio.setRadioVolume(value)),
              )),
              IconButton(
                key: const ValueKey('radio-volume-up'),
                onPressed: () => _adjustVolume(.1),
                icon: Icon(Icons.add_circle_outline_rounded, color: accent),
                tooltip: isEnglish ? 'Up 10%' : 'رفع ١٠٪',
              ),
            ],
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = appPalette.icon;
    final active = _isPlaying;
    final loading = _selected && _audio.loading;
    final error = _selected ? _audio.error : null;
    final status = error != null
        ? error
        : loading
            ? (isEnglish ? 'Connecting to radio…' : 'جارِ الاتصال بالإذاعة…')
            : active
                ? (isEnglish ? 'Live · playing' : 'بث مباشر • جارِ التشغيل')
                : _selected
                    ? (isEnglish ? 'Paused' : 'متوقف مؤقتًا')
                    : (isEnglish ? 'Tap Play to start live radio' : 'اضغط تشغيل لبدء البث');

    return Scaffold(
      appBar: AppBar(title: Text(isEnglish ? 'Radio player' : 'مشغل الإذاعة')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: ConstrainedBox(
              // One player card fills the available screen; on compact phones
              // it can grow and scroll when the volume controls are expanded.
              constraints: BoxConstraints(
                minHeight: math.max(0.0, viewport.maxHeight - 28),
              ),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: .35),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(children: [
                      Container(
                        width: 86,
                        height: 86,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent.withValues(alpha: .10),
                        ),
                        child: Icon(Icons.radio_rounded, color: accent, size: 44),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        widget.station.name,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        status,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: error == null ? scheme.onSurfaceVariant : scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        widget.station.url == egyptianQuranRadioStation.url
                            ? (isEnglish ? 'Cairo radio • Xecod relay'
                                : 'إذاعة القاهرة • بث عبر Xecod')
                            : 'MP3Quran.net',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ]),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                        animation: _wave,
                        builder: (context, _) => SizedBox(
                          height: math.min(165.0, math.max(100.0, viewport.maxHeight * .23)),
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _RadioSineWavePainter(
                              color: accent,
                              phase: _wave.value,
                              active: active,
                            ),
                          ),
                        ),
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // A fixed RTL row gives physical right=stop,
                        // centre=play/resume, physical left=pause in both locales.
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton.filledTonal(
                                key: const ValueKey('radio-stop'),
                                onPressed: _selected
                                    ? () => unawaited(_audio.stopRadio())
                                    : null,
                                tooltip: isEnglish ? 'Stop completely' : 'إيقاف تام',
                                iconSize: 27,
                                icon: const Icon(Icons.stop_rounded),
                              ),
                              const SizedBox(width: 22),
                              SizedBox(
                                width: 82,
                                height: 82,
                                child: FilledButton(
                                  key: const ValueKey('radio-play'),
                                  onPressed: active || loading ? null : _playOrResume,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: accent,
                                    foregroundColor: ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
                                        ? Colors.white
                                        : Colors.black,
                                    disabledBackgroundColor: accent.withValues(alpha: .65),
                                    shape: const CircleBorder(),
                                    padding: EdgeInsets.zero,
                                  ),
                                  child: loading
                                      ? const SizedBox(
                                          width: 30,
                                          height: 30,
                                          child: CircularProgressIndicator(strokeWidth: 2.5),
                                        )
                                      : const Icon(Icons.play_arrow_rounded, size: 43),
                                ),
                              ),
                              const SizedBox(width: 22),
                              IconButton.filledTonal(
                                key: const ValueKey('radio-pause'),
                                onPressed: _selected && _audio.playing
                                    ? _pauseRadio
                                    : null,
                                tooltip: isEnglish ? 'Pause' : 'إيقاف مؤقت',
                                iconSize: 27,
                                icon: const Icon(Icons.pause_rounded),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        _volumeControls(accent, scheme),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioSineWavePainter extends CustomPainter {
  const _RadioSineWavePainter({
    required this.color,
    required this.phase,
    required this.active,
  });

  final Color color;
  final double phase;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final center = size.height / 2;
    final accent = color;
    final baseline = Paint()
      ..color = accent.withValues(alpha: .13)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, center), Offset(width, center), baseline);

    for (var layer = 0; layer < 2; layer++) {
      final path = Path();
      final cycles = 2.3 + layer * .5;
      final amplitude = active ? (size.height * (.24 - .042 * layer)) : 0.0;
      for (var step = 0; step <= 72; step++) {
        final t = step / 72;
        final envelope = math.pow(math.sin(math.pi * t), 1.5).toDouble();
        final wave = math.sin(2 * math.pi * (cycles * t - phase) + layer * .7);
        final y = center + amplitude * envelope * wave;
        final x = width * t;
        if (step == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final paint = Paint()
        ..color = accent.withValues(alpha: layer == 0 ? 1.0 : .36 - layer * .08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = layer == 0 ? 3.3 : 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadioSineWavePainter old) =>
      old.active != active || old.phase != phase || old.color != color;
}

class _RadioLoadError extends StatelessWidget {
  const _RadioLoadError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.wifi_off_rounded, size: 36),
            const SizedBox(height: 12),
            Text(isEnglish ? 'Could not load radio stations. Check your connection.'
                : 'تعذّر تحميل الإذاعات. تحقق من اتصال الإنترنت.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry,
                child: Text(isEnglish ? 'Try again' : 'إعادة المحاولة')),
          ]),
        ),
      );
}
