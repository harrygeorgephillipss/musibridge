import 'package:flutter/material.dart' hide RepeatMode;

import '../../apple_music_module.dart';
import '../../engine/playback_models.dart';
import '../theme/am_theme.dart';
import '../widgets/artwork.dart';
import '../widgets/rows.dart';
import 'now_playing_screen.dart';
import 'position.dart';

/// Persistent mini player shown above the tab bar whenever something is loaded.
/// Tap or swipe up to expand into Now Playing.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return PlayerBuilder(builder: (context, s) {
      final track = s.current;
      return AnimatedSize(
        duration: AmTheme.medium,
        curve: AmTheme.emphasized,
        child: track == null
            ? const SizedBox(width: double.infinity)
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => NowPlayingScreen.open(context),
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < -250) NowPlayingScreen.open(context);
                },
                child: Semantics(
                  button: true,
                  label: 'Now playing: ${track.title} by ${track.artist}. Open player.',
                  child: SizedBox(
                    height: 72,
                    child: Stack(children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                        child: Row(children: [
                          AnimatedSwitcher(
                            duration: AmTheme.medium,
                            child: ArtworkImage(
                              key: ValueKey(track.id),
                              mochyArtwork: track.artwork,
                              size: 50,
                              radius: AmTheme.radiusSmall,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ExcludeSemantics(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                                Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.callout),
                                Text(
                                  s.status == PlaybackStatus.error ? (s.errorMessage ?? 'Playback error') : track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.footnote.copyWith(color: s.status == PlaybackStatus.error ? Theme.of(context).colorScheme.error : null),
                                ),
                              ]),
                            ),
                          ),
                          _PlayPauseButton(snapshot: s, size: 30),
                          IconButton(
                            tooltip: 'Next',
                            onPressed: s.upNext.isEmpty && s.repeat == RepeatMode.off ? null : AppleMusicScope.of(context).player.next,
                            icon: Icon(Icons.skip_next_rounded, size: 30, color: t.textPrimary),
                          ),
                        ]),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 0,
                        child: PositionBuilder(
                          snapshot: s,
                          interval: const Duration(milliseconds: 500),
                          builder: (context, p, d) => LinearProgressIndicator(
                            value: d == null || d.inMilliseconds == 0 ? 0 : (p.inMilliseconds / d.inMilliseconds).clamp(0.0, 1.0),
                            minHeight: 2,
                            backgroundColor: t.separator,
                            color: t.textSecondary,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
      );
    });
  }
}

class _PlayPauseButton extends StatelessWidget {
  const _PlayPauseButton({required this.snapshot, required this.size});

  final PlayerSnapshot snapshot;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final player = AppleMusicScope.of(context).player;
    if (snapshot.status == PlaybackStatus.loading || snapshot.buffering) {
      return SizedBox(
        width: 48,
        height: 48,
        child: Center(child: SizedBox.square(dimension: size * 0.7, child: CircularProgressIndicator(strokeWidth: 2.4, color: t.textPrimary))),
      );
    }
    return IconButton(
      tooltip: snapshot.isPlaying ? 'Pause' : 'Play',
      onPressed: player.togglePlayPause,
      icon: AnimatedSwitcher(
        duration: AmTheme.fast,
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Icon(
          snapshot.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          key: ValueKey(snapshot.isPlaying),
          size: size,
          color: t.textPrimary,
        ),
      ),
    );
  }
}
