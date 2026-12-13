import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../engine/playback_models.dart';
import '../apple_music_home.dart';
import '../screens/album_screen.dart';
import '../screens/artist_screen.dart';
import '../theme/am_theme.dart';
import '../widgets/artwork.dart';
import '../widgets/menus.dart';
import '../widgets/rows.dart';
import '../widgets/states.dart';
import 'audio_info_sheet.dart';
import 'lyrics_view.dart';
import 'position.dart';
import 'queue_sheet.dart';

/// Full-screen, artwork-led player. Background colours come from Apple's
/// artwork metadata and cross-fade between songs. Drag down to dismiss; swipe
/// the artwork sideways to skip.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black54,
      transitionDuration: AmTheme.slow,
      reverseTransitionDuration: AmTheme.medium,
      pageBuilder: (_, _, _) => const NowPlayingScreen(),
      transitionsBuilder: (_, anim, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: AmTheme.emphasized)),
        child: child,
      ),
    ),
  );

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  double _drag = 0;
  bool _lyrics = false;
  double? _scrub;

  void _onDragUpdate(DragUpdateDetails d) => setState(() => _drag = (_drag + d.delta.dy).clamp(0, double.infinity));

  void _onDragEnd(DragEndDetails d) {
    final h = MediaQuery.sizeOf(context).height;
    if (_drag > h * 0.22 || (d.primaryVelocity ?? 0) > 900) {
      Navigator.of(context).pop();
    } else {
      setState(() => _drag = 0);
    }
  }

  void _openInModule(Route<void> route) {
    Navigator.of(context).pop();
    final nav = AppleMusicHome.currentTabNavigator();
    if (nav != null) {
      nav.push(route);
    } else {
      Navigator.of(context, rootNavigator: true).push(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    return PlayerBuilder(
      builder: (context, s) {
        final track = s.current;
        if (track == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
          });
          return const SizedBox.shrink();
        }
        final base = track.artwork?.backgroundColor ?? const Color(0xFF2A2A30);
        final ground = base.asPlayerGround();
        final apple = track.source is AppleTrack ? track.source as AppleTrack : null;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Material(
            type: MaterialType.transparency,
            child: Transform.translate(
              offset: Offset(0, _drag),
              child: GestureDetector(
                onVerticalDragUpdate: _onDragUpdate,
                onVerticalDragEnd: _onDragEnd,
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: ground),
                  duration: AmTheme.slow,
                  builder: (context, c, child) => DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(_drag > 0 ? 24 : 0)),
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c!.lighten(0.06), c, c.darken(0.1)]),
                    ),
                    child: child,
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(brightness: Brightness.dark),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Column(
                          children: [
                            const SizedBox(height: 8),
                            Semantics(
                              button: true,
                              label: 'Close player',
                              child: GestureDetector(
                                onTap: () => Navigator.of(context).pop(),
                                child: Container(
                                  width: 40,
                                  height: 5,
                                  decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(3)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Expanded(
                              child: AnimatedSwitcher(
                                duration: AmTheme.medium,
                                child: _lyrics && apple != null
                                    ? Stack(
                                        key: const ValueKey('lyrics'),
                                        children: [
                                          Positioned.fill(
                                            child: LyricsView(track: apple, snapshot: s, onSeek: module.player.seek),
                                          ),
                                          Positioned(
                                            top: 0,
                                            right: 0,
                                            child: IconButton(
                                              tooltip: 'Full-screen lyrics',
                                              onPressed: () => Navigator.of(context).push(LyricsScreen.route()),
                                              icon: const Icon(Icons.open_in_full_rounded, color: Colors.white70, size: 20),
                                            ),
                                          ),
                                        ],
                                      )
                                    : _ArtworkStage(key: const ValueKey('art'), snapshot: s),
                              ),
                            ),
                            const SizedBox(height: 20),
                            _TitleRow(
                              snapshot: s,
                              apple: apple,
                              onArtist: apple != null && apple.artistIds.isNotEmpty && !apple.isLibrary
                                  ? () => _openInModule(ArtistScreen.route(apple.artistIds.first))
                                  : null,
                              onAlbum: apple?.albumId != null && !apple!.isLibrary ? () => _openInModule(AlbumScreen.route(apple.albumId!)) : null,
                            ),
                            if (s.status == PlaybackStatus.error && s.errorMessage != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(s.errorMessage!, style: const TextStyle(color: Color(0xFFFFB4AB), fontSize: 13)),
                              ),
                            const SizedBox(height: 14),
                            _Scrubber(
                              snapshot: s,
                              scrub: _scrub,
                              enabled: module.player.capabilities.canSeek,
                              onChanged: (v) => setState(() => _scrub = v),
                              onEnd: (d) async {
                                setState(() => _scrub = null);
                                await module.player.seek(d);
                              },
                            ),
                            const SizedBox(height: 8),
                            _Transport(snapshot: s),
                            const SizedBox(height: 10),
                            _BottomBar(
                              snapshot: s,
                              lyricsOn: _lyrics,
                              hasAppleTrack: apple != null,
                              onLyrics: () => setState(() => _lyrics = !_lyrics),
                              onQueue: () => showQueueSheet(context),
                              onInfo: () => showAudioInfoSheet(context, track),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Large artwork that relaxes when paused and swipes to skip.
class _ArtworkStage extends StatelessWidget {
  const _ArtworkStage({super.key, required this.snapshot});

  final PlayerSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final player = AppleMusicScope.of(context).player;
    final track = snapshot.current!;
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest.shortestSide;
        return GestureDetector(
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v < -300) player.next();
            if (v > 300) player.previous();
          },
          child: Center(
            child: AnimatedScale(
              scale: snapshot.isPlaying || snapshot.status == PlaybackStatus.loading ? 1.0 : 0.82,
              duration: AmTheme.slow,
              curve: Curves.easeOutBack,
              child: AnimatedSwitcher(
                duration: AmTheme.medium,
                switchInCurve: AmTheme.emphasized,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: child),
                ),
                child: Semantics(
                  image: true,
                  label: 'Artwork for ${track.album ?? track.title}',
                  child: ArtworkImage(key: ValueKey(track.id), mochyArtwork: track.artwork, size: size, radius: AmTheme.radiusLarge),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TitleRow extends StatefulWidget {
  const _TitleRow({required this.snapshot, required this.apple, this.onArtist, this.onAlbum});

  final PlayerSnapshot snapshot;
  final AppleTrack? apple;
  final VoidCallback? onArtist;
  final VoidCallback? onAlbum;

  @override
  State<_TitleRow> createState() => _TitleRowState();
}

class _TitleRowState extends State<_TitleRow> {
  bool? _favourite;
  String? _loadedFor;

  void _loadFavourite() {
    final apple = widget.apple;
    final module = AppleMusicScope.of(context);
    if (apple == null || !module.auth.isConnected || _loadedFor == apple.id) return;
    _loadedFor = apple.id;
    _favourite = null;
    module.repository
        .isFavourite(apple)
        .then((v) {
          if (mounted && _loadedFor == apple.id) setState(() => _favourite = v);
        })
        .catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    _loadFavourite();
    final track = widget.snapshot.current!;
    final apple = widget.apple;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                    ),
                  ),
                  if (track.isExplicit) const ExplicitBadge(),
                ],
              ),
              const SizedBox(height: 2),
              GestureDetector(
                onTap: widget.onArtist,
                child: Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 18),
                ),
              ),
              if (track.album != null)
                GestureDetector(
                  onTap: widget.onAlbum,
                  child: Text(
                    track.album!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white38, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
        if (_favourite != null)
          IconButton(
            tooltip: _favourite! ? 'Remove from Favourites' : 'Favourite',
            onPressed: () async {
              final module = AppleMusicScope.of(context);
              final messenger = ScaffoldMessenger.maybeOf(context);
              final next = !_favourite!;
              setState(() => _favourite = next);
              try {
                await module.repository.setFavourite(apple!, next);
              } catch (_) {
                if (mounted) {
                  setState(() => _favourite = !next);
                  messenger?.showSnackBar(const SnackBar(content: Text('Couldn’t update Favourites.')));
                }
              }
            },
            icon: Icon(_favourite! ? Icons.star_rounded : Icons.star_outline_rounded, color: Colors.white, size: 26),
          ),
        if (apple != null)
          IconButton(
            tooltip: 'More',
            onPressed: () => showResourceMenu(context, apple),
            icon: Container(
              decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
              padding: const EdgeInsets.all(4),
              child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 20),
            ),
          ),
      ],
    );
  }
}

class _Scrubber extends StatelessWidget {
  const _Scrubber({required this.snapshot, required this.scrub, required this.enabled, required this.onChanged, required this.onEnd});

  final PlayerSnapshot snapshot;
  final double? scrub;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final ValueChanged<Duration> onEnd;

  @override
  Widget build(BuildContext context) {
    return PositionBuilder(
      snapshot: snapshot,
      builder: (context, position, duration) {
        final total = duration?.inMilliseconds ?? 0;
        final value = scrub ?? (total == 0 ? 0.0 : (position.inMilliseconds / total).clamp(0.0, 1.0));
        final shown = Duration(milliseconds: (value * total).round());
        final remaining = Duration(milliseconds: total) - shown;
        const style = TextStyle(color: Colors.white54, fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]);
        return Column(
          children: [
            SliderTheme(
              data: SliderThemeData(
                trackHeight: scrub == null ? 4 : 8,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 0, elevation: 0),
                overlayShape: SliderComponentShape.noOverlay,
                activeTrackColor: Colors.white.withValues(alpha: 0.85),
                inactiveTrackColor: Colors.white24,
                trackShape: const RoundedRectSliderTrackShape(),
              ),
              child: Semantics(
                label: 'Playback position',
                value: '${formatDuration(shown)} of ${formatDuration(Duration(milliseconds: total))}',
                child: Slider(
                  value: value,
                  onChanged: enabled && total > 0 ? onChanged : null,
                  onChangeEnd: enabled && total > 0 ? (v) => onEnd(Duration(milliseconds: (v * total).round())) : null,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(formatDuration(shown), style: style),
                Text(total == 0 ? '--:--' : '-${formatDuration(remaining)}', style: style),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Transport extends StatelessWidget {
  const _Transport({required this.snapshot});

  final PlayerSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final player = AppleMusicScope.of(context).player;
    final s = snapshot;
    final loading = s.status == PlaybackStatus.loading || s.buffering;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          tooltip: 'Previous',
          iconSize: 46,
          onPressed: player.previous,
          icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
        ),
        SizedBox(
          width: 84,
          height: 84,
          child: loading
              ? const Center(
                  child: SizedBox.square(dimension: 40, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)),
                )
              : IconButton(
                  tooltip: s.isPlaying ? 'Pause' : 'Play',
                  iconSize: 70,
                  onPressed: player.togglePlayPause,
                  icon: AnimatedSwitcher(
                    duration: AmTheme.fast,
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: Icon(s.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, key: ValueKey(s.isPlaying), color: Colors.white),
                  ),
                ),
        ),
        IconButton(
          tooltip: 'Next',
          iconSize: 46,
          onPressed: s.upNext.isEmpty && s.repeat == RepeatMode.off ? null : player.next,
          icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
          disabledColor: Colors.white24,
        ),
      ],
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.snapshot,
    required this.lyricsOn,
    required this.hasAppleTrack,
    required this.onLyrics,
    required this.onQueue,
    required this.onInfo,
  });

  final PlayerSnapshot snapshot;
  final bool lyricsOn;
  final bool hasAppleTrack;
  final VoidCallback onLyrics;
  final VoidCallback onQueue;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final player = AppleMusicScope.of(context).player;
    final caps = player.capabilities;
    Widget toggle(IconData icon, String label, bool on, VoidCallback? onTap) => Semantics(
      toggled: on,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: AnimatedContainer(
          duration: AmTheme.fast,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: on ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 22, color: on ? Colors.black87 : Colors.white70),
        ),
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (hasAppleTrack) toggle(Icons.lyrics_outlined, 'Lyrics', lyricsOn, onLyrics) else const SizedBox(width: 48),
        if (caps.canShuffle) toggle(Icons.shuffle_rounded, 'Shuffle', snapshot.shuffle, () => player.setShuffle(!snapshot.shuffle)),
        if (caps.canRepeat)
          toggle(
            snapshot.repeat == RepeatMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            switch (snapshot.repeat) {
              RepeatMode.off => 'Repeat off',
              RepeatMode.all => 'Repeat all',
              RepeatMode.one => 'Repeat one',
            },
            snapshot.repeat != RepeatMode.off,
            player.cycleRepeat,
          ),
        toggle(Icons.graphic_eq_rounded, 'Audio information', false, onInfo),
        toggle(Icons.format_list_bulleted_rounded, 'Queue', false, onQueue),
      ],
    );
  }
}
