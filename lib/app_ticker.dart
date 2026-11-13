import 'dart:async';

/// Callback invoked on every shared tick with the wall-clock time of the tick.
typedef AppTickCallback = void Function(DateTime now);

/// One shared, wall-clock aligned ticker for screens that need to notice the
/// passage of time (date rollover, prayer-cycle change, "next prayer" label).
///
/// Previously each screen owned its own `Timer.periodic`, each drifting on its
/// own phase from the moment the screen opened. This ticker:
///  * runs a single timer for the whole app,
///  * fires on :00 and :30 of every minute (so minute-based UI changes exactly
///    when the minute changes),
///  * re-arms a one-shot timer after every tick (no cumulative drift),
///  * stops completely when nobody is listening.
class AppTicker {
  AppTicker._();

  static final AppTicker instance = AppTicker._();

  static const Duration interval = Duration(seconds: 30);

  final List<AppTickCallback> _listeners = <AppTickCallback>[];
  Timer? _timer;

  bool get isRunning => _timer != null;

  void addListener(AppTickCallback listener) {
    if (_listeners.contains(listener)) return;
    _listeners.add(listener);
    _timer ??= _schedule();
  }

  void removeListener(AppTickCallback listener) {
    _listeners.remove(listener);
    if (_listeners.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Timer _schedule() {
    final now = DateTime.now();
    final intoSlotMs = (now.second % 30) * 1000 + now.millisecond;
    var waitMs = interval.inMilliseconds - intoSlotMs;
    // Avoid a near-immediate double tick when the previous one fired a hair
    // before the boundary.
    if (waitMs < 500) waitMs += interval.inMilliseconds;
    return Timer(Duration(milliseconds: waitMs), _onTimer);
  }

  void _onTimer() {
    _timer = null;
    final now = DateTime.now();
    for (final listener in List<AppTickCallback>.of(_listeners)) {
      // A listener may have been removed by an earlier callback in this loop.
      if (!_listeners.contains(listener)) continue;
      try {
        listener(now);
      } catch (error, stack) {
        Zone.current.handleUncaughtError(error, stack);
      }
    }
    if (_listeners.isNotEmpty) _timer = _schedule();
  }
}
