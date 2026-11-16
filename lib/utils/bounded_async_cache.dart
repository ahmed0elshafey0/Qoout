import 'dart:collection';

/// Bounded LRU cache. A failed evicted request cannot remove its replacement.
class BoundedAsyncCache<K, V> {
  BoundedAsyncCache(this.capacity) : assert(capacity > 0);
  final int capacity;
  final _entries = LinkedHashMap<K, Future<V>>();
  int get length => _entries.length;

  Future<V> get(K key, Future<V> Function() load) {
    final existing = _entries.remove(key);
    if (existing != null) {
      _entries[key] = existing;
      return existing;
    }
    while (_entries.length >= capacity) {
      _entries.remove(_entries.keys.first);
    }
    late final Future<V> operation;
    operation = Future<V>.sync(load).catchError((
      Object error,
      StackTrace stack,
    ) {
      if (identical(_entries[key], operation)) _entries.remove(key);
      Error.throwWithStackTrace(error, stack);
    });
    _entries[key] = operation;
    return operation;
  }
}
