import 'dart:async';
import 'package:qoout/library/metadata_queue.dart';
import 'package:qoout/utils/bounded_async_cache.dart';

void check(bool result, String message) {
  if (!result) throw StateError(message);
}

Future<void> until(bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!ready()) {
    if (DateTime.now().isAfter(deadline)) throw StateError('Timed out');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

Future<void> queueScenarios() async {
  var attempts = 0;
  var online = false;
  final q = MetadataLoadQueue(
    (_) async {
      attempts++;
      if (!online) throw StateError('offline');
    },
    backgroundWorkers: 1,
    retryDelay: const Duration(milliseconds: 1),
  );
  q.start(['book']);
  await until(() => q.hasFailed('book'));
  check(attempts == 3, 'Expected exactly three attempts');
  online = true;
  q.retry('book');
  await until(() => attempts == 4);
  check(!q.hasFailed('book'), 'Explicit retry must clear failure');
  q.dispose();

  var disposedAttempts = 0;
  final disposed = MetadataLoadQueue((_) async {
    disposedAttempts++;
    throw StateError('offline');
  }, retryDelay: const Duration(milliseconds: 20));
  disposed.start(['book']);
  await Future<void>.delayed(const Duration(milliseconds: 2));
  disposed.dispose();
  await Future<void>.delayed(const Duration(milliseconds: 35));
  check(disposedAttempts == 1, 'Disposed queue must cancel retry timers');

  final requests = <String, Completer<void>>{};
  final priority = MetadataLoadQueue(
    (p) => (requests[p] = Completer<void>()).future,
  );
  priority.start(['a', 'b', 'c', 'wanted']);
  priority.prioritize((p) => p == 'wanted');
  check(requests.length == 4, 'Search must use reserved worker');
  priority.dispose();
  for (final request in requests.values) {
    request.complete();
  }
  await Future<void>.delayed(Duration.zero);
}

Future<void> cacheScenarios() async {
  final cache = BoundedAsyncCache<String, int>(2);
  var loads = 0;
  Future<int> load() async => ++loads;
  check(await cache.get('a', load) == 1, 'First load');
  await cache.get('b', load);
  await cache.get('a', load); // a becomes most recently used.
  await cache.get('c', load);
  check(cache.length == 2 && loads == 3, 'Bounded cache and reuse');
  await cache.get('b', load);
  check(loads == 4, 'Least recently used entry must be evicted');

  final pending = Completer<int>();
  final small = BoundedAsyncCache<String, int>(1);
  final old = small.get('same', () => pending.future);
  final handled = old.then<void>((_) {}, onError: (Object _) {});
  await small.get('other', () async => 2);
  final replacement = small.get('same', () async => 3);
  pending.completeError(StateError('old request failed'));
  await handled;
  check(
    identical(replacement, small.get('same', () async => 4)),
    'Old failure must not remove replacement',
  );
  check(await replacement == 3, 'Replacement must survive');
}

Future<void> main() async {
  await queueScenarios();
  await cacheScenarios();
  print(
    'PASS: metadata retries, cancellation, priority, LRU eviction and stale failures',
  );
}
