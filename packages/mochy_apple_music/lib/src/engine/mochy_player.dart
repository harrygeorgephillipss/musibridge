import 'dart:async';

import 'package:flutter/foundation.dart';

import 'music_provider.dart';
import 'playback_models.dart';

/// Mochy's single playback façade. Exactly one provider is active at a time;
/// starting playback on another provider stops the current one first, so two
/// engines never play over each other.
class MochyPlayer extends ChangeNotifier {
  MochyPlayer({Iterable<MusicProvider> providers = const []}) {
    providers.forEach(register);
  }

  final Map<String, MusicProvider> _providers = {};
  MusicProvider? _active;
  StreamSubscription<PlayerSnapshot>? _sub;
  PlayerSnapshot _snapshot = PlayerSnapshot.empty();

  PlayerSnapshot get snapshot => _snapshot;
  MusicProvider? get activeProvider => _active;
  ProviderCapabilities get capabilities => _active?.capabilities ?? const ProviderCapabilities();
  Iterable<MusicProvider> get providers => _providers.values;

  void register(MusicProvider provider) {
    _providers[provider.id] = provider;
  }

  MusicProvider provider(String id) {
    final p = _providers[id];
    if (p == null) throw StateError('No music provider registered as "$id".');
    return p;
  }

  /// Starts [tracks] on their provider (all tracks must share one provider).
  Future<void> playQueue(List<MochyTrack> tracks, {int startIndex = 0, bool shuffle = false}) async {
    if (tracks.isEmpty) return;
    final providerId = tracks.first.providerId;
    if (tracks.any((t) => t.providerId != providerId)) {
      throw ArgumentError('A queue can only contain tracks from one provider.');
    }
    await _activate(provider(providerId));
    await _active!.playQueue(tracks, startIndex: startIndex, shuffle: shuffle);
  }

  Future<void> _activate(MusicProvider next) async {
    if (identical(_active, next)) return;
    final previous = _active;
    await _sub?.cancel();
    if (previous != null) {
      try {
        await previous.stop();
      } catch (_) {
        // The previous engine failing to stop must not block the new one.
      }
    }
    _active = next;
    _snapshot = next.snapshot;
    _sub = next.snapshots.listen((s) {
      _snapshot = s;
      notifyListeners();
    });
    notifyListeners();
  }

  /// Re-attaches to a provider that is already playing natively (e.g. after
  /// the Flutter UI was recreated while background playback continued).
  Future<void> adoptIfPlaying(MusicProvider provider) async {
    final s = provider.snapshot;
    if (_active == null && s.hasTrack && s.status != PlaybackStatus.stopped && s.status != PlaybackStatus.idle) {
      await _activate(provider);
    }
  }

  MusicProvider get _require {
    final a = _active;
    if (a == null) throw StateError('Nothing is playing.');
    return a;
  }

  Future<void> togglePlayPause() => _snapshot.isPlaying ? pause() : play();
  Future<void> play() => _require.play();
  Future<void> pause() => _require.pause();
  Future<void> stop() async => _active?.stop();
  Future<void> next() => _require.next();
  Future<void> previous() => _require.previous();
  Future<void> seek(Duration p) => _require.seek(p);
  Future<void> setShuffle(bool on) => _require.setShuffle(on);
  Future<void> setRepeat(RepeatMode m) => _require.setRepeat(m);
  Future<void> cycleRepeat() => setRepeat(switch (_snapshot.repeat) {
        RepeatMode.off => RepeatMode.all,
        RepeatMode.all => RepeatMode.one,
        RepeatMode.one => RepeatMode.off,
      });
  Future<void> skipTo(int i) => _require.skipTo(i);
  Future<void> removeAt(int i) => _require.removeAt(i);
  Future<void> move(int from, int to) => _require.move(from, to);
  Future<void> clearUpNext() => _require.clearUpNext();

  /// Play Next / Add to Queue. If nothing from that provider is playing, starts it.
  Future<void> insertNext(List<MochyTrack> tracks) => _enqueue(tracks, next: true);
  Future<void> append(List<MochyTrack> tracks) => _enqueue(tracks, next: false);

  Future<void> _enqueue(List<MochyTrack> tracks, {required bool next}) async {
    if (tracks.isEmpty) return;
    final p = provider(tracks.first.providerId);
    if (!identical(p, _active) || !_snapshot.hasTrack) {
      await playQueue(tracks);
      return;
    }
    await (next ? p.insertNext(tracks) : p.append(tracks));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
