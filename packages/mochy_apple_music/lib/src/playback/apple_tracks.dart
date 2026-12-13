import '../domain/models.dart';
import '../engine/playback_models.dart';

const appleMusicProviderId = 'apple_music';

extension AppleTrackPlayback on AppleTrack {
  /// The unified-player representation of this song. Uses the catalogue id,
  /// which is what Apple's Android SDK plays.
  MochyTrack toMochyTrack() => MochyTrack(
        providerId: appleMusicProviderId,
        id: catalogId ?? id,
        title: name,
        artist: artistName,
        album: albumName,
        artwork: artwork?.toMochyArtwork(),
        duration: duration,
        isExplicit: isExplicit,
        source: this,
      );
}

extension AppleArtworkPlayback on AppleArtwork {
  MochyArtwork toMochyArtwork() => MochyArtwork(
        urlForSize: url,
        backgroundColor: backgroundColor,
        primaryTextColor: textColor1,
        secondaryTextColor: textColor2,
      );
}

/// Playable unified tracks from a list, keeping the index of [start] stable.
({List<MochyTrack> tracks, int startIndex}) playableQueue(List<AppleTrack> list, [AppleTrack? start]) {
  final tracks = <MochyTrack>[];
  var startIndex = 0;
  for (final t in list) {
    if (!t.isPlayable) continue;
    if (start != null && identical(t, start)) startIndex = tracks.length;
    tracks.add(t.toMochyTrack());
  }
  return (tracks: tracks, startIndex: startIndex);
}
