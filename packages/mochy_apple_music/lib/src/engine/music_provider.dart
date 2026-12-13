import 'dart:async';

import 'playback_models.dart';

/// The contract every music source in Mochy implements.
///
/// Each provider owns its own audio engine (Mochy's local player, Apple's
/// MusicKit player, …). The UI only talks to [MochyPlayer], which forwards to
/// the active provider. Protected audio never leaves its provider's engine.
abstract interface class MusicProvider {
  String get id;
  String get displayName;
  ProviderCapabilities get capabilities;

  PlayerSnapshot get snapshot;
  Stream<PlayerSnapshot> get snapshots;

  Future<void> playQueue(List<MochyTrack> tracks, {int startIndex = 0, bool shuffle = false});
  Future<void> play();
  Future<void> pause();

  /// Stops playback and releases audio focus. Called when another provider takes over.
  Future<void> stop();
  Future<void> next();
  Future<void> previous();
  Future<void> seek(Duration position);
  Future<void> setShuffle(bool enabled);
  Future<void> setRepeat(RepeatMode mode);
  Future<void> skipTo(int queueIndex);
  Future<void> insertNext(List<MochyTrack> tracks);
  Future<void> append(List<MochyTrack> tracks);
  Future<void> removeAt(int queueIndex);
  Future<void> move(int from, int to);
  Future<void> clearUpNext();

  Future<void> dispose();
}

/// Thrown when a provider is asked for something its capabilities exclude.
class UnsupportedPlaybackOperation implements Exception {
  const UnsupportedPlaybackOperation(this.message);
  final String message;
  @override
  String toString() => message;
}
