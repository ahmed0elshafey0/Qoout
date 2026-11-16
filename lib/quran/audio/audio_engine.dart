import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:qcf_quran/qcf_quran.dart';

import '../../app_localizations.dart';
import '../../app_palette.dart';
import '../../qoout_prefs.dart';
import 'audio_catalog.dart';
import 'audio_downloads.dart';
import 'audio_models.dart';
import 'audio_assets.dart';
import 'audio_notifications.dart';

/// App-wide lifetime. Leaving the Mushaf does not dispose background playback.
class QuranAudioController extends ChangeNotifier {
  QuranAudioController._() {
    appPalette.addListener(_refreshArtwork);
  }
  static final instance = QuranAudioController._();
  QuranReciter reciter = quranReciters.first;
  AudioVerse? current;
  AudioRange? range;
  bool active = false, loading = false, playing = false;
  bool repeatRange = false, repeatAyah = false, followVerse = true;
  int ayahPass = 1;
  AudioDownloadStatus? download;
  String? error;
  Duration position = Duration.zero, duration = Duration.zero;
  _QuranAudioHandler? _handler;
  Future<void>? _preparing;
  Future<_QuranAudioHandler>? _initializing;
  Uri? _artUri;
  int _artGeneration = 0;
  Future<void> _refreshArtwork() async {
    if (_handler == null) return;
    final generation = ++_artGeneration;
    final artwork = await QuranMediaNotifications.artwork();
    if (generation != _artGeneration) return;
    _artUri = artwork;
    if (active && current != null) _handler?._setMedia(current!);
  }

  bool notificationsBlocked = false;

  Future<void> refreshNotifications() async {
    try {
      notificationsBlocked = !await QuranMediaNotifications.enabled();
      notifyListeners();
    } catch (e) {
      debugPrint('Quran notification status: $e');
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      await QuranMediaNotifications.openSettings();
    } catch (e) {
      debugPrint('Quran notification settings: $e');
    }
  }

  void _emit() => notifyListeners();

  Future<void> prepare() => _preparing ??= _loadPreferences();
  Future<void> _loadPreferences() async {
    final prefs = await QoootPrefs.instance();
    reciter = quranReciterById(prefs.getInt('quran_audio_reader_v1'));
    repeatRange = prefs.getBool('quran_audio_repeat_range_v1') ?? false;
    repeatAyah = prefs.getBool('quran_audio_repeat_ayah_v1') ?? false;
    followVerse = prefs.getBool('quran_audio_follow_v1') ?? true;
    notifyListeners();
  }

  /// Register a single media session early, without starting audio or asking permission.
  Future<void> initializeMediaControls() async {
    await _ready();
  }

  Future<_QuranAudioHandler> _ready() async {
    await prepare();
    if (_handler != null) return _handler!;
    return _initializing ??= _initialize();
  }

  Future<_QuranAudioHandler> _initialize() async {
    try {
      try {
        notificationsBlocked = !await QuranMediaNotifications.enabled(
          requestPermission: false,
        );
      } catch (e) {
        debugPrint('Quran notification permission: $e');
      }
      _artUri = await QuranMediaNotifications.artwork();
      final handler = await AudioService.init<_QuranAudioHandler>(
        builder: () => _QuranAudioHandler(this),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.qoout.quran_audio_silent_v2',
          androidNotificationChannelName: 'تلاوة القرآن الكريم',
          androidNotificationChannelDescription:
              'أدوات تشغيل تلاوة القرآن في الإشعارات وشاشة القفل',
          androidNotificationIcon: 'drawable/ic_stat_qoout',
          androidShowNotificationBadge: true,
          androidNotificationOngoing: false,
          androidResumeOnClick: true,
          androidNotificationClickStartsActivity: true,
          androidStopForegroundOnPause: false,
        ),
      );
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _handler = handler;
      unawaited(_refreshArtwork());
      AudioService.asyncError.listen((error) {
        debugPrint('Quran media session error: $error');
        notificationsBlocked = true;
        notifyListeners();
      });
      // Do not force-enable media buttons here: the plugin plays an AudioTrack
      // probe, which can click or interrupt another app during cold startup.
      return handler;
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    error = e is FormatException
        ? tr(
            'توقيتات هذا التسجيل غير متاحة لهذه السورة. اختر قارئًا آخر.',
            'Verse timings for this recording are unavailable. Choose another reciter.',
          )
        : tr(
            'تعذّر تشغيل التلاوة. راجع الاتصال والمساحة المتاحة ثم أعد المحاولة.',
            'Unable to play. Check your connection and free space, then retry.',
          );
    loading = false;
    playing = false;
    download = null;
    debugPrint('Quran audio: $e');
    notifyListeners();
  }

  Future<void> start(AudioVerse verse, {AudioRange? selection}) =>
      _guard(() async {
        final handler = await _ready();
        try {
          notificationsBlocked = !await QuranMediaNotifications.enabled(
            requestPermission: true,
          );
        } catch (error) {
          debugPrint('Quran notification permission: $error');
        }
        final selected = selection ?? AudioRange.surah(verse);
        await handler.start(selected, verse);
      });

  Future<void> playUntil(AudioVerse end, AudioVerse pageStart) async {
    final start = active && current != null && current!.compareTo(end) <= 0
        ? current!
        : pageStart.compareTo(end) <= 0
        ? pageStart
        : end;
    await this.start(start, selection: AudioRange(start, end));
  }

  AudioVerse? _downloadedStart;
  Future<void> selectDownloaded(QuranReciter reader, AudioVerse verse) async {
    await prepare();
    await _handler?.stop();
    reciter = reader;
    _downloadedStart = verse;
    final prefs = await QoootPrefs.instance();
    await prefs.setInt('quran_audio_reader_v1', reader.id);
    error = null;
    notifyListeners();
  }

  Future<void> toggle(AudioVerse fallback) => _guard(() async {
    if (!active) {
      final selected = _downloadedStart;
      _downloadedStart = null;
      final startVerse = selected != null &&
          getPageNumber(selected.surah, selected.ayah) == getPageNumber(fallback.surah, fallback.ayah)
          ? selected : fallback;
      await start(startVerse);
      return;
    }
    final handler = await _ready();
    if (playing) {
      await handler.pause();
    } else {
      await handler.play();
    }
  });
  Future<void> previous() => _guard(() async {
    await (await _ready()).skipToPrevious();
  });
  Future<void> next() => _guard(() async {
    await (await _ready()).skipToNext();
  });
  Future<void> close() => _guard(() async {
    await _handler?.stop();
    error = null;
    notifyListeners();
  });

  Future<void> selectReciter(QuranReciter value) => _guard(() async {
    await prepare();
    if (reciter.id == value.id) return;
    final wasActive = active,
        resume = playing,
        verse = current,
        selected = range;
    await _handler?.stop();
    reciter = value;
    error = null;
    final prefs = await QoootPrefs.instance();
    await prefs.setInt('quran_audio_reader_v1', value.id);
    notifyListeners();
    if (wasActive && verse != null && selected != null) {
      await (await _ready()).start(selected, verse, autoplay: resume);
    }
  });

  Future<void> configure({
    required AudioRange selection,
    required bool repeatRange,
    required bool repeatAyah,
    required bool followVerse,
  }) => _guard(() async {
    await prepare();
    await _handler?.stop();
    this.repeatRange = repeatRange;
    this.repeatAyah = repeatAyah;
    this.followVerse = followVerse;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('quran_audio_repeat_range_v1', repeatRange);
    await prefs.setBool('quran_audio_repeat_ayah_v1', repeatAyah);
    await prefs.setBool('quran_audio_follow_v1', followVerse);
    await start(selection.start, selection: selection);
  });
}

class _Superseded implements Exception {}

class _QuranAudioHandler extends BaseAudioHandler {
  _QuranAudioHandler(this.c) {
    _player.playerStateStream.listen((state) {
      if (!c.loading) {
        c.playing =
            state.playing && state.processingState != ProcessingState.completed;
      }
      _broadcast();
      c._emit();
      if (state.processingState == ProcessingState.completed &&
          !_advancing &&
          c.active &&
          !c.loading) {
        _advancing = true;
        unawaited(_complete().whenComplete(() => _advancing = false));
      }
    });
    _player
        .createPositionStream(
          minPeriod: const Duration(milliseconds: 200),
          maxPeriod: const Duration(milliseconds: 300),
        )
        .listen(_positionChanged);
    _player.errorStream.listen((e) {
      if (c.active && !c.loading) {
        _wantedPlay = false;
        c._fail(e);
        _broadcast(error: e.toString());
      }
    });
  }
  final QuranAudioController c;
  final AudioPlayer _player = AudioPlayer();
  QuranAudioTimings? _timings;
  int _generation = 0, _clipStart = 0, _clipEnd = 0;
  bool _wantedPlay = false, _advancing = false;
  int? _downloadReader, _downloadSurah;
  Future<void> _operations = Future<void>.value();

  Future<void> _serial(Future<void> Function() work) {
    final next = _operations.catchError((Object _) {}).then((_) => work());
    _operations = next;
    return next;
  }

  void _check(int generation) {
    if (generation != _generation) throw _Superseded();
  }

  Future<void> start(
    AudioRange range,
    AudioVerse at, {
    bool autoplay = true,
  }) async {
    if (!range.contains(at)) throw ArgumentError('Verse is outside range');
    final generation = ++_generation;
    // Cancel only the old pending job. A completed cache is never removed here.
    final oldReader = _downloadReader, oldSurah = _downloadSurah;
    _downloadReader = null;
    _downloadSurah = null;
    if (oldReader != null && oldSurah != null) {
      await QuranAudioDownloads.cancel(oldReader, oldSurah);
    }
    if (generation != _generation) return;
    _wantedPlay = autoplay;
    c.range = range;
    c.current = at;
    c.active = true;
    c.error = null;
    c.loading = true;
    c.playing = autoplay;
    c.download = null;
    c.ayahPass = 1;
    c.position = Duration.zero;
    c.duration = Duration.zero;
    _setMedia(at);
    _broadcast();
    c._emit();
    await _serial(() => _load(at, generation));
  }

  void _setMedia(AudioVerse verse) {
    final item = MediaItem(
      id: '${c.reciter.id}:${verse.surah}',
      title: isEnglish
          ? getSurahNameEnglish(verse.surah)
          : getSurahNameArabic(verse.surah),
      album: tr('القرآن الكريم', 'The Holy Quran'),
      artist: c.reciter.label,
      artUri: c._artUri,
      displayTitle: isEnglish
          ? getSurahNameEnglish(verse.surah)
          : 'سورة ${getSurahNameArabic(verse.surah)}',
      displaySubtitle:
          '${c.reciter.label} • ${tr('الآية', 'Ayah')} ${verse.ayah}',
      playable: true,
      duration: c.duration,
    );
    mediaItem.add(item);
    queue.add([item]);
  }

  Future<void> _load(AudioVerse at, int generation) async {
    final reader = c.reciter;
    try {
      _check(generation);
      await _player.pause();
      _check(generation);
      _timings = await QuranAudioAssets.load(reader, at.surah);
      _check(generation);
      // Resolve timings before downloading. Never play a guessed verse boundary.
      // Include the recording's basmalah/intro when starting ayah one.
      final begin = at.ayah == 1 ? 0 : _timings!.verse(at).startMs;
      final endAyah = c.repeatAyah
          ? at.ayah
          : c.range!.end.surah == at.surah
          ? c.range!.end.ayah
          : _timings!.chapter(at.surah).length;
      final end = _timings!.verse(AudioVerse(at.surah, endAyah)).endMs;
      var status = await QuranAudioDownloads.call(
        'enqueue',
        reader.id,
        at.surah,
        title:
            '${tr('تحميل سورة', 'Downloading')} ${isEnglish ? getSurahNameEnglish(at.surah) : getSurahNameArabic(at.surah)}',
        artist: reader.label,
      );
      if (generation != _generation) {
        if (status.state != 'complete') {
          await QuranAudioDownloads.cancel(reader.id, at.surah);
        }
        throw _Superseded();
      }
      _downloadReader = reader.id;
      _downloadSurah = at.surah;
      while (status.state != 'complete') {
        _check(generation);
        c.download = status;
        c._emit();
        if (status.state == 'failed' || status.state == 'missing') {
          throw FileSystemException(
            'Download ${status.reason ?? status.state}',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        _check(generation);
        status = await QuranAudioDownloads.call('status', reader.id, at.surah);
      }
      _check(generation);
      _downloadReader = null;
      _downloadSurah = null;
      if (status.path == null) {
        throw const FileSystemException('Missing audio file');
      }
      _clipStart = begin;
      _clipEnd = end;
      // One local MP3 with a precise clip. Native decoding enforces the range
      // end even while the UI is backgrounded; a Dart polling timer does not.
      final loadedDuration = await _player.setAudioSource(
        ClippingAudioSource(
          child: AudioSource.file(status.path!),
          start: Duration(milliseconds: begin),
          end: Duration(milliseconds: end),
        ),
      );
      _check(generation);
      c.duration = loadedDuration ?? Duration(milliseconds: end - begin);
      c.position = Duration.zero;
      c.loading = false;
      c.download = null;
      _setMedia(at);
      _broadcast();
      c._emit();
      if (_wantedPlay) _playWithoutWaiting(generation);
    } on _Superseded {
      // A newer user command owns state and the player now.
    } catch (e) {
      if (generation != _generation) return;
      _wantedPlay = false;
      await _player.stop();
      c._fail(e);
      _broadcast(error: e.toString());
    }
  }

  void _playWithoutWaiting(int generation) {
    unawaited(
      _player.play().catchError((Object e) {
        if (generation == _generation) {
          _wantedPlay = false;
          c._fail(e);
          _broadcast(error: e.toString());
        }
      }),
    );
  }

  void _positionChanged(Duration position) {
    if (!c.active || c.loading || _timings == null || c.current == null) return;
    c.position = position;
    final absolute = (_clipStart + position.inMilliseconds)
        .clamp(_clipStart, _clipEnd - 1)
        .toInt();
    final verse = AudioVerse(
      c.current!.surah,
      _timings!.ayahAt(c.current!.surah, absolute),
    );
    if (verse != c.current && c.range!.contains(verse)) {
      c.current = verse;
      _setMedia(verse);
    }
    _broadcast();
    c._emit();
  }

  Future<void> _complete() async {
    if (!c.active || c.current == null || !_wantedPlay) return;
    final generation = _generation;
    try {
      final step = nextAudioStep(
        range: c.range!,
        current: c.current!,
        repeatAyah: c.repeatAyah,
        repeatRange: c.repeatRange,
        pass: c.ayahPass,
      );
      if (step != null && step.pass > 1) {
        c.ayahPass = step.pass;
        await _player.seek(Duration.zero);
        if (generation == _generation && _wantedPlay) {
          _playWithoutWaiting(generation);
        }
      } else if (step != null) {
        await _continueAt(step.verse, generation);
      } else {
        _wantedPlay = false;
        c.playing = false;
        await _player.pause();
        _broadcast();
        c._emit();
      }
    } catch (e) {
      if (generation == _generation) {
        _wantedPlay = false;
        c._fail(e);
        _broadcast(error: e.toString());
      }
    }
  }

  Future<void> _continueAt(AudioVerse at, int generation) async {
    if (generation != _generation) return;
    c.current = at;
    c.ayahPass = 1;
    c.loading = true;
    c.playing = _wantedPlay;
    c.download = null;
    c.position = Duration.zero;
    c.duration = Duration.zero;
    _setMedia(at);
    _broadcast();
    c._emit();
    await _serial(() => _load(at, generation));
  }

  @override
  Future<void> play() async {
    if (!c.active || c.current == null) return;
    _wantedPlay = true;
    c.playing = true;
    if (c.loading) {
      _broadcast();
      c._emit();
      return;
    }
    if (c.error != null) {
      await start(c.range!, c.current!);
      return;
    }
    if (_player.processingState == ProcessingState.completed) {
      await start(c.range!, c.range!.start);
      return;
    }
    _playWithoutWaiting(_generation);
    _broadcast();
    c._emit();
  }

  @override
  Future<void> pause() async {
    _wantedPlay = false;
    c.playing = false;
    await _player.pause();
    _broadcast();
    c._emit();
  }

  @override
  Future<void> seek(Duration position) async {
    if (!c.active || c.loading) return;
    final milliseconds = position.inMilliseconds
        .clamp(0, c.duration.inMilliseconds)
        .toInt();
    await _player.seek(Duration(milliseconds: milliseconds));
  }

  @override
  Future<void> skipToNext() async {
    final next = c.current?.next;
    if (!c.active || next == null || !c.range!.contains(next)) return;
    await start(c.range!, next, autoplay: _wantedPlay);
  }

  @override
  Future<void> skipToPrevious() async {
    final previous = c.current?.previous;
    if (!c.active || c.current == null) return;
    await start(
      c.range!,
      previous != null && c.range!.contains(previous)
          ? previous
          : c.range!.start,
      autoplay: _wantedPlay,
    );
  }

  @override
  Future<void> stop() async {
    ++_generation;
    _wantedPlay = false;
    final reader = _downloadReader, surah = _downloadSurah;
    _downloadReader = null;
    _downloadSurah = null;
    c.active = false;
    c.playing = false;
    c.loading = false;
    c.download = null;
    c.error = null;
    _broadcast();
    c._emit();
    if (reader != null && surah != null) {
      await QuranAudioDownloads.cancel(reader, surah);
    }
    await _serial(() => _player.stop());
    await super.stop();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode mode) async {
    if (mode != AudioServiceRepeatMode.none &&
        mode != AudioServiceRepeatMode.all)
      return;
    c.repeatRange = mode == AudioServiceRepeatMode.all;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('quran_audio_repeat_range_v1', c.repeatRange);
    _broadcast();
    c._emit();
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == 'qoout_stop') {
      await stop();
      return null;
    }
    if (name == 'qoout_toggle_repeat') {
      await setRepeatMode(
        c.repeatRange
            ? AudioServiceRepeatMode.none
            : AudioServiceRepeatMode.all,
      );
      return null;
    }
    return super.customAction(name, extras);
  }

  void _broadcast({String? error}) {
    final processing = !c.active
        ? AudioProcessingState.idle
        : c.loading
        ? AudioProcessingState.loading
        : error != null || c.error != null
        ? AudioProcessingState.error
        : switch (_player.processingState) {
            ProcessingState.idle => AudioProcessingState.idle,
            ProcessingState.loading => AudioProcessingState.loading,
            ProcessingState.buffering => AudioProcessingState.buffering,
            ProcessingState.ready => AudioProcessingState.ready,
            ProcessingState.completed => AudioProcessingState.completed,
          };
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          c.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.custom(
            androidIcon: 'drawable/ic_stat_repeat',
            label: c.repeatRange
                ? tr('إلغاء التكرار', 'Disable repeat')
                : tr('تكرار التلاوة', 'Repeat recitation'),
            name: 'qoout_toggle_repeat',
          ),
          MediaControl.custom(
            androidIcon: 'drawable/ic_stat_stop',
            label: tr('إيقاف', 'Stop'),
            name: 'qoout_stop',
          ),
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.stop,
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
        },
        androidCompactActionIndices: const [0, 1, 2],
        repeatMode: c.repeatRange
            ? AudioServiceRepeatMode.all
            : AudioServiceRepeatMode.none,
        processingState: processing,
        queueIndex: c.active ? 0 : null,
        playing: c.active && c.playing,
        updatePosition: c.position,
        bufferedPosition: c.duration,
        errorCode: processing == AudioProcessingState.error ? 1 : null,
        errorMessage: c.error,
      ),
    );
  }
}
