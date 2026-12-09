import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:qcf_quran/qcf_quran.dart';

import '../../app_localizations.dart';
import '../../tafsir/tafsir_catalog.dart' show quranVerseCounts;
import '../../app_palette.dart';
import '../../radio/radio_catalog.dart' show egyptianQuranRadioStation;
import '../../qoout_prefs.dart';
import 'audio_catalog.dart';
import 'audio_downloads.dart';
import 'audio_models.dart';
import 'audio_assets.dart';
import 'audio_notifications.dart';
import 'mukhtasar_cache.dart';
import 'mukhtasar_surah_cache.dart';

/// App-wide lifetime. Leaving the Mushaf does not dispose background playback.
class QuranAudioController extends ChangeNotifier {
  QuranAudioController._() {
    appPalette.addListener(_refreshArtwork);
  }
  static final instance = QuranAudioController._();
  static const _reciterKey = 'quran_audio_reader_v1';
  QuranReciter reciter = quranReciters.first;
  AudioVerse? current;
  AudioRange? range;
  bool active = false, loading = false, playing = false;
  /// Online radio shares the one MediaSession with Quran playback.
  bool radioActive = false;
  bool radioMayBeBehind = false;
  String? radioStationName, radioStreamUrl;
  /// Player-level volume (not the system device volume), from 0 to 1.
  double radioVolume = 1.0;
  /// Tafsir uses the exact same AudioService handler, media notification,
  /// persistent player and Mushaf verse highlighting as Quran recitation.
  bool mukhtasar = false;
  /// One full-surah MP3 has no trusted verse timing. Hide Mushaf highlighting.
  bool mukhtasarWholeSurah = false;
  bool repeatRange = false, repeatAyah = false, followVerse = true;
  int repeatAyahCount = 3; // 2..10, saved in app preferences.
  int ayahPass = 1;
  AudioDownloadStatus? download;
  String? error;
  Duration position = Duration.zero, duration = Duration.zero;

  /// Mushaf bar progress within the original recording, even when the
  /// player has clipped off the verses before the chosen starting point.
  double get playbackProgress {
    final handler = _handler;
    final verse = current;
    final timings = handler?._timings;
    if (!mukhtasar && handler != null && !handler._singleAyah &&
        verse != null && timings != null && duration > Duration.zero) {
      final surahEnd = timings.chapter(verse.surah).last.endMs;
      final elapsed = handler._clipStart + position.inMilliseconds;
      return (elapsed / surahEnd).clamp(0.0, 1.0).toDouble();
    }
    final total = duration.inMilliseconds;
    return total > 0
        ? (position.inMilliseconds / total).clamp(0.0, 1.0).toDouble()
        : 0.0;
  }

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
    reciter = quranReciterById(prefs.getInt(_reciterKey));
    repeatRange = prefs.getBool('quran_audio_repeat_range_v1') ?? false;
    repeatAyah = prefs.getBool('quran_audio_repeat_ayah_v1') ?? false;
    repeatAyahCount = (prefs.getInt('quran_audio_repeat_ayah_count_v1') ?? 3).clamp(2, 10).toInt();
    followVerse = prefs.getBool('quran_audio_follow_v1') ?? true;
    radioVolume = (prefs.getInt('qoout_radio_volume_v1') ?? 100).clamp(0, 100).toDouble() / 100.0;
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
    error = radioActive
        ? tr('تعذر تشغيل الإذاعة. تحقق من الإنترنت أو جرّب محطة أخرى.',
            'Radio stream unavailable. Check your connection or try another station.')
        : mukhtasar
        ? tr(
            'تعذّر تحميل المختصر الصوتي. تحقق من الإنترنت ومساحة التخزين ثم أعد المحاولة. السور المكتملة تُشغّل دون إنترنت.',
            'Could not download audio tafsir. Check your connection and free space, then retry. Completed surahs play offline.',
          )
        : e is FormatException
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

  /// Play a station with the existing AudioService session and lock-screen
  /// controls. Starting recitation replaces radio playback and vice versa.
  Future<void> startRadio({required String name, required String url}) =>
      _guard(() async {
        final uri = Uri.tryParse(url);
        if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
          throw const FormatException('Invalid secure radio stream');
        }
        final handler = await _ready();
        await handler.playRadio(name: name, url: uri.toString());
      });

  Future<void> toggleRadio() => _guard(() async {
    if (!radioActive) return;
    final handler = await _ready();
    if (playing) {
      await handler.pause();
    } else {
      await handler.play();
    }
  });

  Future<void> syncRadioToLive() => _guard(() async {
    if (!radioActive || loading) return;
    final name = radioStationName, url = radioStreamUrl;
    final handler = _handler;
    if (name == null || url == null || handler == null) return;
    await handler.playRadio(name: name, url: url);
  });

  Future<void> stopRadio() => _guard(() async {
    if (radioActive) await _handler?.stop();
  });

  Future<void> setRadioVolume(double value) async {
    radioVolume = value.clamp(0.0, 1.0).toDouble();
    notifyListeners();
    try {
      if (radioActive) {
        final handler = await _ready();
        // The handler reads the most recent value, even during rapid dragging.
        if (radioActive) await handler.applyRadioVolume();
      }
      final prefs = await QoootPrefs.instance();
      await prefs.setInt('qoout_radio_volume_v1', (radioVolume * 100).round());
    } catch (e) {
      debugPrint('Radio volume adjustment failed: $e');
    }
  }

  Future<void> startSingleAyah(AudioVerse verse) =>
      _startRecitation(AudioRange(verse, verse), verse, singleAyah: true);

  Future<void> start(AudioVerse verse, {AudioRange? selection}) =>
      _startRecitation(selection ?? AudioRange.surah(verse), verse);

  Future<void> _startRecitation(
    AudioRange selection,
    AudioVerse verse, {
    bool singleAyah = false,
  }) =>
      _guard(() async {
        final handler = await _ready();
        try {
          notificationsBlocked = !await QuranMediaNotifications.enabled(
            requestPermission: true,
          );
        } catch (error) {
          debugPrint('Quran notification permission: $error');
        }
        await _rememberReciter(reciter);
        await handler.start(selection, verse, singleAyah: singleAyah);
      });

  /// A full-surah recording starts at its beginning, even if a later verse
  /// was long-pressed. Without validated timestamps we cannot seek to ayah N.
  /// Keep the same player/media notification, but disable ayah highlighting.
  Future<void> startMukhtasar(AudioVerse verse) => _guard(() async {
    final handler = await _ready();
    try {
      notificationsBlocked = !await QuranMediaNotifications.enabled(
        requestPermission: true,
      );
    } catch (error) {
      debugPrint('Mukhtasar notification permission: $error');
    }
    await handler.start(AudioRange.surah(verse), verse, mukhtasar: true);
  });

  Future<void> playUntil(AudioVerse end, AudioVerse pageStart) async {
    final start = active && current != null && current!.compareTo(end) <= 0
        ? current!
        : pageStart.compareTo(end) <= 0
        ? pageStart
        : end;
    await this.start(start, selection: AudioRange(start, end));
  }

  Future<void> _rememberReciter(QuranReciter reader) async {
    final prefs = await QoootPrefs.instance();
    if (prefs.getInt(_reciterKey) != reader.id) {
      await prefs.setInt(_reciterKey, reader.id);
    }
  }

  AudioVerse? _downloadedStart;
  Future<void> selectDownloaded(QuranReciter reader, AudioVerse verse) async {
    await prepare();
    await _handler?.stop();
    reciter = reader;
    _downloadedStart = verse;
    await _rememberReciter(reader);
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
    if (reciter.id == value.id && !mukhtasar) return;
    final wasActive = active,
        resume = playing,
        verse = current,
        selected = range;
    final singleAyah = _handler?._singleAyah ?? false;
    await _handler?.stop();
    reciter = value;
    error = null;
    await _rememberReciter(value);
    notifyListeners();
    if (wasActive && verse != null && selected != null) {
      await (await _ready()).start(selected, verse, autoplay: resume, singleAyah: singleAyah);
    }
  });

  Future<void> configure({
    required AudioRange selection,
    required bool repeatRange,
    required bool repeatAyah,
    required int repeatAyahCount,
    required bool followVerse,
  }) => _guard(() async {
    await prepare();
    if (repeatAyahCount < 2 || repeatAyahCount > 10) {
      throw RangeError.range(repeatAyahCount, 2, 10, 'repeatAyahCount');
    }
    final wasWholeSurah = active && mukhtasarWholeSurah;
    if (!wasWholeSurah) await _handler?.stop();
    this.repeatRange = repeatRange;
    this.repeatAyah = repeatAyah;
    this.repeatAyahCount = repeatAyahCount;
    this.followVerse = followVerse;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('quran_audio_repeat_range_v1', repeatRange);
    await prefs.setBool('quran_audio_repeat_ayah_v1', repeatAyah);
    await prefs.setInt('quran_audio_repeat_ayah_count_v1', repeatAyahCount);
    await prefs.setBool('quran_audio_follow_v1', followVerse);
    if (wasWholeSurah) {
      // A one-file audio tafsir must never become ordinary Quran recitation
      // merely because the user opened its playback settings.
      _handler?._broadcast();
      notifyListeners();
    } else {
      await start(selection.start, selection: selection);
    }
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
          c.radioActive) {
        _wantedPlay = false;
        c.playing = false;
        _broadcast();
        c._emit();
      }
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
    _player.currentIndexStream.listen((index) {
      if (!c.active || !c.mukhtasar || c.mukhtasarWholeSurah || c.loading ||
          _mukhtasarSurah == null || index == null) {
        return;
      }
      final verse = AudioVerse(_mukhtasarSurah!, index + 1);
      if (c.current != verse) {
        c.current = verse;
        c.position = Duration.zero;
        _setMedia(verse);
        c._emit();
      }
    });
    _player.durationStream.listen((value) {
      if (c.active && c.mukhtasar && !c.loading) {
        c.duration = value ?? Duration.zero;
        _broadcast();
        c._emit();
      }
    });
    _player.errorStream.listen((e) {
      if ((c.active || c.radioActive) && !c.loading) {
        _wantedPlay = false;
        c._fail(e);
        _broadcast(error: e.toString());
      }
    });
  }
  final QuranAudioController c;
  final AudioPlayer _player = AudioPlayer();

  Future<void> applyRadioVolume() => _player.setVolume(c.radioVolume);
  QuranAudioTimings? _timings;
  int? _mukhtasarSurah;
  int _generation = 0, _clipStart = 0, _clipEnd = 0;
  bool _wantedPlay = false, _advancing = false;
  bool _singleAyah = false;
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
    bool mukhtasar = false,
    bool singleAyah = false,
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
    _singleAyah = singleAyah;
    c.range = range;
    c.radioActive = false;
    c.radioStationName = null;
    c.radioStreamUrl = null;
    c.mukhtasar = mukhtasar;
    // Until a verified complete verse cache is found, the only legitimate
    // stream is the whole-surah edition without ayah synchronization.
    c.mukhtasarWholeSurah = mukhtasar;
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

  Future<void> playRadio({required String name, required String url}) async {
    _singleAyah = false;
    final generation = ++_generation;
    final oldReader = _downloadReader, oldSurah = _downloadSurah;
    _downloadReader = null;
    _downloadSurah = null;
    // A radio and Mushaf recitation can never play simultaneously.
    c.active = false;
    c.radioActive = true;
    c.radioMayBeBehind = false;
    c.radioStationName = name;
    c.radioStreamUrl = url;
    c.mukhtasar = false;
    c.mukhtasarWholeSurah = false;
    c.current = null;
    c.range = null;
    c.error = null;
    c.loading = true;
    c.playing = true;
    c.position = Duration.zero;
    c.duration = Duration.zero;
    _wantedPlay = true;
    _setRadioMedia();
    _broadcast();
    c._emit();
    if (oldReader != null && oldSurah != null) {
      await QuranAudioDownloads.cancel(oldReader, oldSurah);
    }
    try {
      await _serial(() async {
        _check(generation);
        await _player.stop();
        _check(generation);
        await applyRadioVolume();
        _check(generation);
        await _player.setUrl(url);
        _check(generation);
      });
      if (generation != _generation) return;
      c.loading = false;
      c.error = null;
      _broadcast();
      c._emit();
      if (_wantedPlay) _playWithoutWaiting(generation);
    } on _Superseded {
      // A newer station or a Quran recitation now owns the player.
    } catch (e) {
      if (generation != _generation) return;
      _wantedPlay = false;
      await _player.stop();
      c._fail(e);
      _broadcast(error: e.toString());
    }
  }

  void _setRadioMedia() {
    final name = c.radioStationName;
    final url = c.radioStreamUrl;
    if (name == null || url == null) return;
    final item = MediaItem(
      id: url,
      title: name,
      album: tr('الراديو الإسلامي', 'Islamic radio'),
      artist: url == egyptianQuranRadioStation.url
          ? 'إذاعة القرآن الكريم من القاهرة'
          : 'MP3Quran.net',
      artUri: c._artUri,
      playable: true,
    );
    mediaItem.add(item);
    queue.add([item]);
  }

  void _setMedia(AudioVerse verse) {
    final item = MediaItem(
      id: c.mukhtasar ? 'mukhtasar:${verse.surah}' : '${c.reciter.id}:${verse.surah}',
      title: isEnglish
          ? getSurahNameEnglish(verse.surah)
          : getSurahNameArabic(verse.surah),
      album: c.mukhtasar ? tr('التفسير الصوتي', 'Audio tafsir') : tr('القرآن الكريم', 'The Holy Quran'),
      artist: c.mukhtasar
          ? tr('صابر عبد الحكم • عبد الله الأسمري', 'Sabir Abd Al-Hakam • Abdullah Al-Asmari')
          : c.reciter.label,
      artUri: c._artUri,
      displayTitle: isEnglish
          ? getSurahNameEnglish(verse.surah)
          : 'سورة ${getSurahNameArabic(verse.surah)}',
      displaySubtitle: c.mukhtasarWholeSurah
          ? tr('محفوظة دون إنترنت • بدون تتبع الآيات', 'Saved offline • no verse tracking')
          : '${c.mukhtasar ? tr('المختصر الصوتي', 'Audio Mukhtasar') : c.reciter.label} • ${tr('الآية', 'Ayah')} ${verse.ayah}',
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
      // Radio's independent gain must not affect Quran recitation.
      await _player.setVolume(1.0);
      _check(generation);
      _timings = null;
      _mukhtasarSurah = null;
      if (c.mukhtasar) {
        await _loadMukhtasar(at, generation);
        return;
      }
      _timings = await QuranAudioAssets.load(reader, at.surah);
      _check(generation);
      // Resolve timings before downloading. Never play a guessed verse boundary.
      // Include the recording's basmalah/intro when starting ayah one.
      final begin = !_singleAyah && at.ayah == 1 ? 0 : _timings!.verse(at).startMs;
      final endAyah = c.repeatAyah
          ? at.ayah
          : c.range!.end.surah == at.surah
          ? c.range!.end.ayah
          : _timings!.chapter(at.surah).length;
      final end = _timings!.verse(AudioVerse(at.surah, endAyah)).endMs;
      final UriAudioSource source;
      if (_singleAyah) {
        final status = await QuranAudioDownloads.call('status', reader.id, at.surah);
        _check(generation);
        source = status.state == 'complete' && status.path != null
            ? AudioSource.file(status.path!)
            : AudioSource.uri(Uri.parse(reader.url(at.surah)));
      } else {
        source = await _downloadSurahSource(reader, at, generation);
      }
      _check(generation);
      _clipStart = begin;
      _clipEnd = end;
      final loadedDuration = await _player.setAudioSource(
        ClippingAudioSource(
          child: source,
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

  Future<UriAudioSource> _downloadSurahSource(
    QuranReciter reader,
    AudioVerse at,
    int generation,
  ) async {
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
    return AudioSource.file(status.path!);
  }

  Future<void> _loadMukhtasar(AudioVerse at, int generation) async {
    // Preserve previously downloaded, manifest-verified per-verse files, if any.
    // MP3Quran's tafsir=1 is a *different* tafsir (Tabari). Do not call it or
    // try to infer ayah boundaries from a full-surah MP3.
    final verified = await MukhtasarCache.instance.cachedVerseFiles(at.surah);
    _check(generation);
    if (verified != null) {
      await _player.setAudioSources(
        [for (final file in verified) AudioSource.file(file.path)],
        initialIndex: at.ayah - 1,
        initialPosition: Duration.zero,
      );
      _check(generation);
      c.mukhtasarWholeSurah = false;
      _mukhtasarSurah = at.surah;
      c.position = Duration.zero;
      c.duration = _player.duration ?? Duration.zero;
      c.download = null;
      c.loading = false;
      _setMedia(at);
      _broadcast();
      c._emit();
      if (_wantedPlay) _playWithoutWaiting(generation);
      return;
    }

    // The authentic edition is one MP3 per surah. Download the ENTIRE file
    // once, commit it to app support storage, then always play the local MP3.
    // Without verse timestamps we start at the beginning and do not highlight.
    // Older verified per-ayah cache remains supported by the branch above.
    try {
      final local = await MukhtasarSurahCache.instance.ensureSurah(
        at.surah,
        cancelled: () => generation != _generation,
        onProgress: (bytes, total) {
          if (generation != _generation) return;
          c.download = AudioDownloadStatus({
            'state': 'downloading',
            'bytes': bytes,
            'total': total ?? 0,
          });
          c._emit();
        },
      );
      _check(generation);
      final loaded = await _player.setAudioSource(AudioSource.file(local.path));
      _check(generation);
      c.mukhtasarWholeSurah = true;
      c.current = AudioVerse(at.surah, 1);
      c.position = Duration.zero;
      c.duration = loaded ?? _player.duration ?? Duration.zero;
      c.download = null;
      c.loading = false;
      _setMedia(c.current!);
      _broadcast();
      c._emit();
      if (_wantedPlay) _playWithoutWaiting(generation);
    } on MukhtasarDownloadCancelled {
      throw _Superseded();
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
    if (!c.active || c.loading || c.current == null) return;
    if (c.mukhtasar) {
      c.position = position;
      _broadcast();
      c._emit();
      return;
    }
    if (_timings == null) return;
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
      if (c.mukhtasar) {
        if (c.repeatRange && c.range != null) {
          await _player.seek(Duration.zero,
              index: c.mukhtasarWholeSurah ? null : c.range!.start.ayah - 1);
          if (generation == _generation && _wantedPlay) {
            _playWithoutWaiting(generation);
          }
        } else {
          _wantedPlay = false;
          c.playing = false;
          await _player.pause();
          _broadcast();
          c._emit();
        }
        return;
      }
      final step = _singleAyah
          ? null
          : nextAudioStep(
              range: c.range!,
              current: c.current!,
              repeatAyah: c.repeatAyah,
              repeatRange: c.repeatRange,
              pass: c.ayahPass,
              repeatCount: c.repeatAyahCount,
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
    if (c.radioActive) {
      if (c.loading) {
        _wantedPlay = true;
        c.playing = true;
        _broadcast();
        c._emit();
        return;
      }
      if (c.error != null || _player.processingState == ProcessingState.completed) {
        final name = c.radioStationName, url = c.radioStreamUrl;
        if (name != null && url != null) await playRadio(name: name, url: url);
        return;
      }
      _wantedPlay = true;
      c.playing = true;
      _playWithoutWaiting(_generation);
      _broadcast();
      c._emit();
      return;
    }
    if (!c.active || c.current == null) return;
    _wantedPlay = true;
    c.playing = true;
    if (c.loading) {
      _broadcast();
      c._emit();
      return;
    }
    if (c.error != null) {
      await start(c.range!, c.current!, mukhtasar: c.mukhtasar, singleAyah: _singleAyah);
      return;
    }
    if (_player.processingState == ProcessingState.completed) {
      await start(c.range!, c.range!.start, mukhtasar: c.mukhtasar, singleAyah: _singleAyah);
      return;
    }
    _playWithoutWaiting(_generation);
    _broadcast();
    c._emit();
  }

  @override
  Future<void> pause() async {
    if (c.radioActive) c.radioMayBeBehind = true;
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
    if (c.mukhtasarWholeSurah && !c.loading) {
      await seek(c.position + const Duration(seconds: 15));
      return;
    }
    if (c.mukhtasar && !c.loading && c.current != null &&
        c.current!.ayah < quranVerseCounts[c.current!.surah - 1]) {
      await _player.seek(Duration.zero, index: c.current!.ayah);
      return;
    }
    if (c.mukhtasar) return;
    final next = c.current?.next;
    if (!c.active || next == null || !c.range!.contains(next)) return;
    await start(c.range!, next, autoplay: _wantedPlay);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_singleAyah) {
      await seek(Duration.zero);
      return;
    }
    if (c.mukhtasarWholeSurah && !c.loading) {
      final back = c.position - const Duration(seconds: 15);
      await seek(back < Duration.zero ? Duration.zero : back);
      return;
    }
    if (c.mukhtasar && !c.loading && c.current != null) {
      await _player.seek(Duration.zero, index: (c.current!.ayah - 2).clamp(0, quranVerseCounts[c.current!.surah - 1] - 1));
      return;
    }
    if (c.mukhtasar) return;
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
    _singleAyah = false;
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
    c.mukhtasar = false;
    c.mukhtasarWholeSurah = false;
    c.radioActive = false;
    c.radioStationName = null;
    c.radioStreamUrl = null;
    _mukhtasarSurah = null;
    // Drop the previous MediaItem/queue so Android cannot retain the last
    // station's notification artwork/title after a full stop.
    mediaItem.add(null);
    queue.add(const <MediaItem>[]);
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
        mode != AudioServiceRepeatMode.all) {
      return;
    }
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
    if (!c.radioActive && !c.active) {
      // AudioService removes its foreground media notification when idle.
      // Don't advertise play/pause for a session the user fully stopped.
      playbackState.add(PlaybackState(
        controls: const [],
        processingState: AudioProcessingState.idle,
        playing: false,
      ));
      return;
    }
    if (c.radioActive) {
      final processing = c.loading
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
      playbackState.add(PlaybackState(
        controls: [
          c.playing ? MediaControl.pause : MediaControl.play,
          MediaControl(
            androidIcon: 'drawable/ic_stat_stop',
            label: tr('إيقاف', 'Stop'),
            action: MediaAction.stop,
          ),
        ],
        systemActions: const {
          MediaAction.play, MediaAction.pause, MediaAction.playPause,
          MediaAction.stop,
        },
        // audio_service derives compact slots from the native notification actions.
        processingState: processing,
        queueIndex: 0,
        playing: c.playing,
        errorCode: processing == AudioProcessingState.error ? 1 : null,
        errorMessage: c.error,
      ));
      return;
    }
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
