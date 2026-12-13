import 'dart:async';

import '../data/errors.dart';
import '../engine/music_provider.dart';
import '../engine/playback_models.dart';
import '../native/apple_music_native.dart';
import '../settings/audio_settings.dart';
import 'apple_tracks.dart';

/// [MusicProvider] backed by Apple's official MusicKit player running natively.
///
/// Flutter never touches audio: it sends commands over the platform channel and
/// mirrors the state the native `MediaPlayerController` reports. The native
/// queue is the source of truth for order and position; this class keeps the
/// rich metadata (artwork, album, explicit flag) for the ids it reports.
class AppleMusicProvider implements MusicProvider {
  AppleMusicProvider({
    required AppleMusicNative native,
    required AudioSettings settings,
    required Future<void> Function() ensureAuthorized,
    void Function()? onAuthorizationRejected,
  })  : _native = native,
        _settings = settings,
        _ensureAuthorized = ensureAuthorized,
        _onAuthorizationRejected = onAuthorizationRejected;

  final AppleMusicNative _native;
  final AudioSettings _settings;
  final Future<void> Function() _ensureAuthorized;
  final void Function()? _onAuthorizationRejected;

  final _controller = StreamController<PlayerSnapshot>.broadcast();
  final Map<String, MochyTrack> _known = {};
  StreamSubscription<Map<String, Object?>>? _eventSub;
  PlayerSnapshot _snapshot = PlayerSnapshot.empty().copyWith(providerId: appleMusicProviderId);
  NativeCapabilities? _nativeCaps;

  @override
  String get id => appleMusicProviderId;

  @override
  String get displayName => 'Apple Music';

  @override
  PlayerSnapshot get snapshot => _snapshot;

  @override
  Stream<PlayerSnapshot> get snapshots => _controller.stream;

  NativeCapabilities? get nativeCapabilities => _nativeCaps;

  @override
  ProviderCapabilities get capabilities => ProviderCapabilities(
        canInsertNext: true,
        canAppend: true,
        canRemove: true,
        canReorder: true,
        canClearUpNext: true,
        notes: [
          if (_nativeCaps?.queueInsertion != true)
            'Play Next and Add to Queue rebuild Apple’s queue; the current song continues from the same position after a brief pause.',
          if (_nativeCaps?.queueEditing != true)
            'Removing or reordering songs rebuilds Apple’s queue; the current song continues from the same position after a brief pause.',
        ],
      );

  /// Subscribes to native events and adopts any playback already running
  /// (background playback survives the Flutter UI being destroyed).
  Future<void> initialize() async {
    _eventSub ??= _native.events.listen(_onEvent, onError: (Object _) {});
    try {
      _nativeCaps = await _native.capabilities();
      if (_nativeCaps!.sdkAvailable) _applyNativeState(await _native.state());
    } on AppleMusicException {
      // Non-Android platforms: the module still browses; playback reports unsupported.
    }
  }

  void _onEvent(Map<String, Object?> e) {
    switch (e['event']) {
      case 'state':
        _applyNativeState(e);
      case 'error':
        final code = e['code']?.toString() ?? 'PLAYBACK_ERROR';
        final err = mapNativeError(code, e['message']?.toString());
        if (err.kind == AppleMusicErrorKind.authorizationRequired) _onAuthorizationRejected?.call();
        _emit(_snapshot.copyWith(status: PlaybackStatus.error, errorMessage: err.message, errorCode: code));
    }
  }

  void _applyNativeState(Map<String, Object?> s) {
    if (s.isEmpty) return;
    final queue = <MochyTrack>[];
    for (final raw in (s['queue'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final id = raw['id']?.toString();
      if (id == null) continue;
      queue.add(_known[id] ??
          MochyTrack(
            providerId: appleMusicProviderId,
            id: id,
            title: raw['title']?.toString() ?? '',
            artist: raw['artist']?.toString() ?? '',
            album: raw['album']?.toString(),
            duration: _ms(raw['durationMs']),
          ));
    }
    _emit(PlayerSnapshot(
      providerId: appleMusicProviderId,
      queue: queue.isEmpty ? _snapshot.queue : queue,
      index: (s['index'] as num?)?.toInt() ?? _snapshot.index,
      status: _status(s['status']?.toString()),
      buffering: s['buffering'] == true,
      position: _ms(s['positionMs']) ?? Duration.zero,
      duration: _ms(s['durationMs']),
      shuffle: s['shuffle'] == true,
      repeat: switch (s['repeat']) {
        'one' => RepeatMode.one,
        'all' => RepeatMode.all,
        _ => RepeatMode.off,
      },
      updatedAt: DateTime.now(),
    ));
  }

  static Duration? _ms(Object? v) => v is num && v >= 0 ? Duration(milliseconds: v.toInt()) : null;

  static PlaybackStatus _status(String? s) => switch (s) {
        'playing' => PlaybackStatus.playing,
        'paused' => PlaybackStatus.paused,
        'loading' => PlaybackStatus.loading,
        'stopped' => PlaybackStatus.stopped,
        'error' => PlaybackStatus.error,
        _ => PlaybackStatus.idle,
      };

  void _emit(PlayerSnapshot s) {
    _snapshot = s;
    if (!_controller.isClosed) _controller.add(s);
  }

  Future<void> _guardStart() async {
    if (!_settings.allowCellularStreaming && await _native.isActiveNetworkMetered()) {
      throw const AppleMusicException(
        AppleMusicErrorKind.cellularBlocked,
        'Streaming over mobile data is turned off in Mochy’s Apple Music settings.',
      );
    }
    await _ensureAuthorized();
  }

  @override
  Future<void> playQueue(List<MochyTrack> tracks, {int startIndex = 0, bool shuffle = false}) async {
    if (tracks.isEmpty) return;
    await _guardStart();
    for (final t in tracks) {
      _known[t.id] = t;
    }
    final index = startIndex.clamp(0, tracks.length - 1);
    _emit(_snapshot.copyWith(
      queue: tracks,
      index: index,
      status: PlaybackStatus.loading,
      position: Duration.zero,
      duration: tracks[index].duration,
      shuffle: shuffle,
      clearError: true,
    ));
    await _native.playSongs([for (final t in tracks) t.id], startIndex: index, shuffle: shuffle);
  }

  /// Starts an Apple Music radio station when the bundled SDK supports it.
  Future<void> playStation(String stationId) async {
    if (_nativeCaps?.stationPlayback != true) {
      throw const AppleMusicException(AppleMusicErrorKind.unsupported,
          'Apple’s Android MusicKit SDK in this build can’t play radio stations.');
    }
    await _guardStart();
    _emit(_snapshot.copyWith(queue: const [], index: -1, status: PlaybackStatus.loading, clearError: true));
    await _native.playStation(stationId);
  }

  @override
  Future<void> play() async {
    if (_snapshot.status == PlaybackStatus.stopped || _snapshot.status == PlaybackStatus.idle) {
      if (_snapshot.queue.isNotEmpty) {
        await playQueue(_snapshot.queue, startIndex: _snapshot.index < 0 ? 0 : _snapshot.index);
      }
      return;
    }
    await _native.play();
  }

  @override
  Future<void> pause() => _native.pause();

  @override
  Future<void> stop() => _native.stop();

  @override
  Future<void> next() => _native.next();

  @override
  Future<void> previous() => _native.previous();

  @override
  Future<void> seek(Duration position) async {
    _emit(_snapshot.copyWith(position: position));
    await _native.seekTo(position.inMilliseconds);
  }

  @override
  Future<void> setShuffle(bool enabled) => _native.setShuffle(enabled);

  @override
  Future<void> setRepeat(RepeatMode mode) => _native.setRepeat(mode.name);

  @override
  Future<void> skipTo(int queueIndex) async {
    final q = _snapshot.queue;
    if (queueIndex < 0 || queueIndex >= q.length) return;
    await _guardStart();
    if (_nativeCaps?.queueEditing == true) {
      _emit(_snapshot.copyWith(index: queueIndex, position: Duration.zero, status: PlaybackStatus.loading));
      await _native.skipToIndex(queueIndex);
      return;
    }
    // Without queue editing, re-prepare the queue as shown, starting at the
    // chosen song. Shown order is kept, so shuffle is not re-applied.
    _emit(_snapshot.copyWith(index: queueIndex, position: Duration.zero, status: PlaybackStatus.loading));
    await _native.playSongs([for (final t in q) t.id], startIndex: queueIndex);
  }

  @override
  Future<void> insertNext(List<MochyTrack> tracks) => _insert(tracks, afterCurrent: true);

  @override
  Future<void> append(List<MochyTrack> tracks) => _insert(tracks, afterCurrent: false);

  Future<void> _insert(List<MochyTrack> tracks, {required bool afterCurrent}) async {
    if (tracks.isEmpty) return;
    for (final t in tracks) {
      _known[t.id] = t;
    }
    if (_nativeCaps?.queueInsertion == true) {
      await _native.insertSongs([for (final t in tracks) t.id], afterCurrent: afterCurrent);
      return;
    }
    final q = [..._snapshot.queue];
    final at = afterCurrent ? _snapshot.index + 1 : q.length;
    q.insertAll(at.clamp(0, q.length), tracks);
    await _rebuild(q, _snapshot.index);
  }

  @override
  Future<void> removeAt(int queueIndex) async {
    final q = [..._snapshot.queue];
    if (queueIndex < 0 || queueIndex >= q.length || queueIndex == _snapshot.index) {
      throw const UnsupportedPlaybackOperation('The song that is playing can’t be removed from the queue.');
    }
    if (_nativeCaps?.queueEditing == true) {
      await _native.removeAt(queueIndex);
      return;
    }
    q.removeAt(queueIndex);
    await _rebuild(q, queueIndex < _snapshot.index ? _snapshot.index - 1 : _snapshot.index);
  }

  @override
  Future<void> move(int from, int to) async {
    final q = [..._snapshot.queue];
    if (from < 0 || from >= q.length || to < 0 || to >= q.length || from == to) return;
    if (_nativeCaps?.queueEditing == true) {
      await _native.moveItem(from, to);
      return;
    }
    final currentId = _snapshot.current?.id;
    final item = q.removeAt(from);
    q.insert(to, item);
    final newIndex = currentId == null ? _snapshot.index : q.indexWhere((t) => t.id == currentId);
    await _rebuild(q, newIndex);
  }

  @override
  Future<void> clearUpNext() async {
    final i = _snapshot.index;
    if (i < 0) return;
    if (_nativeCaps?.queueEditing == true) {
      // Remove from the end so earlier positions stay valid.
      for (var k = _snapshot.queue.length - 1; k > i; k--) {
        await _native.removeAt(k);
      }
      return;
    }
    await _rebuild(_snapshot.queue.sublist(0, i + 1), i);
  }

  /// Replaces Apple's queue with [queue], resuming the current song where it was.
  Future<void> _rebuild(List<MochyTrack> queue, int index) async {
    if (queue.isEmpty || index < 0) return;
    final position = _snapshot.positionAt(DateTime.now());
    final wasPlaying = _snapshot.isPlaying;
    _emit(_snapshot.copyWith(queue: queue, index: index));
    await _native.playSongs(
      [for (final t in queue) t.id],
      startIndex: index,
      startPositionMs: position.inMilliseconds,
      shuffle: false,
      playWhenReady: wasPlaying,
    );
  }

  @override
  Future<void> dispose() async {
    await _eventSub?.cancel();
    await _controller.close();
  }
}
