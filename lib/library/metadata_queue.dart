import 'dart:async';

/// Three background workers; search has an independent reserved worker.
class MetadataLoadQueue {
  MetadataLoadQueue(
    this.load, {
    this.backgroundWorkers = 3,
    this.onChanged,
    this.retryDelay = const Duration(seconds: 2),
  });
  final Future<void> Function(String) load;
  final int backgroundWorkers;
  final void Function()? onChanged;
  final Duration retryDelay;
  final List<String> _pending = [];
  final Set<String> _active = {};
  final Set<String> _known = {};
  bool Function(String) _matches = (_) => false;
  final Map<String, int> _attempts = {};
  final Map<String, Timer> _timers = {};
  final Set<String> _failed = {};
  Set<String> _previousMatches = {};
  bool _disposed = false;
  int _background = 0;
  bool _urgent = false;
  bool hasFailed(String path) => _failed.contains(path);

  void start(Iterable<String> paths) {
    if (_disposed) return;
    for (final path in paths) {
      if (_known.add(path)) _pending.add(path);
    }
    _pump();
  }

  void retry(String path) {
    if (_disposed || !_failed.remove(path)) return;
    _attempts.remove(path);
    _pending.add(path);
    onChanged?.call();
    _pump();
  }

  void prioritize(bool Function(String) matches) {
    if (_disposed) return;
    // Retry when a failed book newly becomes a search match, not on every key.
    final currentMatches = _known.where(matches).toSet();
    final newlyMatched = _failed
        .where(
          (p) => currentMatches.contains(p) && !_previousMatches.contains(p),
        )
        .toList();
    _previousMatches = currentMatches;
    _matches = matches;
    for (final path in newlyMatched) {
      retry(path);
    }
    _pump();
  }

  void _pump() {
    if (_disposed) return;
    if (!_urgent) {
      final i = _pending.indexWhere(_matches);
      if (i >= 0) {
        _urgent = true;
        _run(_pending.removeAt(i), true);
      }
    }
    while (_background < backgroundWorkers && _pending.isNotEmpty) {
      final i = _pending.indexWhere(_matches);
      _background++;
      _run(_pending.removeAt(i < 0 ? 0 : i), false);
    }
  }

  void _run(String path, bool urgent) {
    _active.add(path);
    unawaited(
      Future<void>.sync(() => load(path))
          .then((_) {
            _attempts.remove(path);
          })
          .catchError((Object _, StackTrace __) {
            if (_disposed) return;
            final attempt = (_attempts[path] ?? 0) + 1;
            _attempts[path] = attempt;
            if (attempt < 3) {
              _timers[path] = Timer(retryDelay * attempt, () {
                _timers.remove(path);
                if (!_disposed) {
                  _pending.add(path);
                  _pump();
                }
              });
            } else {
              _failed.add(path);
            }
          })
          .whenComplete(() {
            _active.remove(path);
            if (urgent) {
              _urgent = false;
            } else {
              _background--;
            }
            if (!_disposed) onChanged?.call();
            _pump();
          }),
    );
  }

  void dispose() {
    _disposed = true;
    _pending.clear();
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
  }
}
