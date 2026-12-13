/// In-memory memoisation for API reads, so moving between screens does not
/// refetch. Personal data uses short lifetimes; nothing is persisted to disk.
class MemoCache {
  MemoCache({this.maxEntries = 200});

  final int maxEntries;
  final _entries = <String, ({Object? value, DateTime expires})>{};
  final _inflight = <String, Future<Object?>>{};

  Future<T> get<T>(String key, Duration ttl, Future<T> Function() load, {bool refresh = false}) async {
    final hit = _entries[key];
    if (!refresh && hit != null && hit.expires.isAfter(DateTime.now())) return hit.value as T;
    final pending = _inflight[key];
    if (pending != null) return await pending as T;
    final future = load();
    _inflight[key] = future;
    try {
      final value = await future;
      _entries.remove(key);
      _entries[key] = (value: value, expires: DateTime.now().add(ttl));
      while (_entries.length > maxEntries) {
        _entries.remove(_entries.keys.first);
      }
      return value;
    } finally {
      _inflight.removeWhere((k, _) => k == key);
    }
  }

  void invalidate(bool Function(String key) test) => _entries.removeWhere((k, _) => test(k));

  void clear() => _entries.clear();
}
