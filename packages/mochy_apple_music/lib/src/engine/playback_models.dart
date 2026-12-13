import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

/// Provider-neutral playback types shared by every music source in Mochy.

enum PlaybackStatus { idle, loading, playing, paused, stopped, error }

enum RepeatMode { off, all, one }

@immutable
class MochyArtwork {
  const MochyArtwork({required this.urlForSize, this.backgroundColor, this.primaryTextColor, this.secondaryTextColor});

  /// Returns an image URL for roughly [px] × [px] physical pixels.
  final String Function(int px) urlForSize;
  final Color? backgroundColor;
  final Color? primaryTextColor;
  final Color? secondaryTextColor;
}

/// A track as the player and UI see it, whichever provider plays it.
@immutable
class MochyTrack {
  const MochyTrack({
    required this.providerId,
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.artwork,
    this.duration,
    this.isExplicit = false,
    this.source,
  });

  /// e.g. `apple_music`, `mochy_local`.
  final String providerId;

  /// Provider-specific playable id (Apple: catalogue song id).
  final String id;
  final String title;
  final String artist;
  final String? album;
  final MochyArtwork? artwork;
  final Duration? duration;
  final bool isExplicit;

  /// The provider's own model (e.g. `AppleTrack`) for navigation and menus.
  final Object? source;

  @override
  bool operator ==(Object other) => other is MochyTrack && other.providerId == providerId && other.id == id;

  @override
  int get hashCode => Object.hash(providerId, id);
}

/// What a provider can actually do. The UI hides controls whose capability is false,
/// so no button is ever shown that would not work.
@immutable
class ProviderCapabilities {
  const ProviderCapabilities({
    this.canSeek = true,
    this.canShuffle = true,
    this.canRepeat = true,
    this.canSkipToIndex = true,
    this.canInsertNext = false,
    this.canAppend = false,
    this.canRemove = false,
    this.canReorder = false,
    this.canClearUpNext = false,
    this.notes = const [],
  });

  final bool canSeek;
  final bool canShuffle;
  final bool canRepeat;
  final bool canSkipToIndex;
  final bool canInsertNext;
  final bool canAppend;
  final bool canRemove;
  final bool canReorder;
  final bool canClearUpNext;

  /// Human-readable caveats shown in the queue / settings (e.g. "Reordering
  /// restarts the current song from the same position").
  final List<String> notes;
}

@immutable
class PlayerSnapshot {
  const PlayerSnapshot({
    this.providerId,
    this.queue = const [],
    this.index = -1,
    this.status = PlaybackStatus.idle,
    this.buffering = false,
    this.position = Duration.zero,
    this.duration,
    this.shuffle = false,
    this.repeat = RepeatMode.off,
    this.errorMessage,
    this.errorCode,
    required this.updatedAt,
  });

  static PlayerSnapshot empty() => PlayerSnapshot(updatedAt: DateTime.now());

  final String? providerId;
  final List<MochyTrack> queue;
  final int index;
  final PlaybackStatus status;
  final bool buffering;

  /// Position at [updatedAt]; use [positionAt] for a live value.
  final Duration position;
  final Duration? duration;
  final bool shuffle;
  final RepeatMode repeat;
  final String? errorMessage;
  final String? errorCode;
  final DateTime updatedAt;

  MochyTrack? get current => index >= 0 && index < queue.length ? queue[index] : null;
  bool get isPlaying => status == PlaybackStatus.playing;
  bool get hasTrack => current != null;
  List<MochyTrack> get upNext => index + 1 < queue.length ? queue.sublist(index + 1) : const [];
  List<MochyTrack> get history => index > 0 ? queue.sublist(0, index) : const [];

  /// Extrapolates the position while playing so progress bars move smoothly
  /// between native updates without polling the platform channel.
  Duration positionAt(DateTime now) {
    var p = position;
    if (status == PlaybackStatus.playing && !buffering) p += now.difference(updatedAt);
    final d = duration ?? current?.duration;
    if (d != null && p > d) return d;
    return p < Duration.zero ? Duration.zero : p;
  }

  PlayerSnapshot copyWith({
    String? providerId,
    List<MochyTrack>? queue,
    int? index,
    PlaybackStatus? status,
    bool? buffering,
    Duration? position,
    Duration? duration,
    bool? shuffle,
    RepeatMode? repeat,
    String? errorMessage,
    String? errorCode,
    bool clearError = false,
    DateTime? updatedAt,
  }) =>
      PlayerSnapshot(
        providerId: providerId ?? this.providerId,
        queue: queue ?? this.queue,
        index: index ?? this.index,
        status: status ?? this.status,
        buffering: buffering ?? this.buffering,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        shuffle: shuffle ?? this.shuffle,
        repeat: repeat ?? this.repeat,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        errorCode: clearError ? null : (errorCode ?? this.errorCode),
        updatedAt: updatedAt ?? DateTime.now(),
      );
}
