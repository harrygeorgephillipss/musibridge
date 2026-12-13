import 'dart:async';

import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../engine/playback_models.dart';
import '../../lyrics/lyrics.dart';
import '../theme/am_theme.dart';
import '../widgets/artwork.dart';
import '../widgets/rows.dart';
import 'position.dart';

/// Lyrics from the configured [LyricsSource]. Synced lyrics highlight and
/// follow the current line; scrolling by hand pauses following for a moment;
/// tapping a line seeks to it. Nothing is shown that the source did not supply.
class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.track, required this.snapshot, required this.onSeek, this.fullScreen = false});

  final AppleTrack track;
  final PlayerSnapshot snapshot;
  final Future<void> Function(Duration) onSeek;
  final bool fullScreen;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  Future<Lyrics?>? _future;
  String? _forId;
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  int _current = -1;
  DateTime _userScrolledAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _resume;

  @override
  void dispose() {
    _scroll.dispose();
    _resume?.cancel();
    super.dispose();
  }

  void _ensureLoaded() {
    if (_forId == widget.track.id) return;
    _forId = widget.track.id;
    _keys.clear();
    _current = -1;
    _future = AppleMusicScope.of(context).lyrics.lyricsFor(widget.track);
  }

  void _follow(int line) {
    if (line == _current) return;
    _current = line;
    if (DateTime.now().difference(_userScrolledAt) < const Duration(seconds: 4)) return;
    final ctx = _keys[line]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, alignment: 0.3, duration: AmTheme.medium, curve: AmTheme.emphasized);
    }
  }

  @override
  Widget build(BuildContext context) {
    _ensureLoaded();
    return FutureBuilder<Lyrics?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(color: Colors.white54, strokeWidth: 2));
        }
        final lyrics = snap.data;
        if (lyrics == null || snap.hasError) return const _Unavailable();
        return NotificationListener<UserScrollNotification>(
          onNotification: (_) {
            _userScrolledAt = DateTime.now();
            return false;
          },
          child: PositionBuilder(
            snapshot: widget.snapshot,
            interval: const Duration(milliseconds: 200),
            builder: (context, position, _) {
              final line = lyrics.lineAt(position);
              if (lyrics.synced) WidgetsBinding.instance.addPostFrameCallback((_) => _follow(line));
              return ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                  stops: [0, 0.08, 0.88, 1],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: ListView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.symmetric(vertical: widget.fullScreen ? 160 : 40),
                  itemCount: lyrics.lines.length + (lyrics.attribution == null ? 0 : 1),
                  itemBuilder: (context, i) {
                    if (i == lyrics.lines.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: Text(lyrics.attribution!, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                      );
                    }
                    final l = lyrics.lines[i];
                    final active = !lyrics.synced || i == line;
                    return Padding(
                      key: _keys.putIfAbsent(i, GlobalKey.new),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: GestureDetector(
                        onTap: lyrics.synced && l.start != null ? () => widget.onSeek(l.start!) : null,
                        child: AnimatedDefaultTextStyle(
                          duration: AmTheme.medium,
                          style: TextStyle(
                            fontSize: widget.fullScreen ? 30 : 26,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: active ? Colors.white : Colors.white.withValues(alpha: lyrics.synced && i < line ? 0.28 : 0.38),
                          ),
                          child: Text(l.text),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.lyrics_outlined, color: Colors.white38, size: 44),
        SizedBox(height: 14),
        Text('Lyrics aren’t available', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        Text('There are no licensed lyrics for this song in Mochy.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 14)),
      ]),
    );
  }
}

/// Full-screen lyrics over a blurred artwork ground.
class LyricsScreen extends StatelessWidget {
  const LyricsScreen({super.key});

  static Route<void> route() => PageRouteBuilder(
        pageBuilder: (_, _, _) => const LyricsScreen(),
        transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
      );

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    return PlayerBuilder(builder: (context, s) {
      final track = s.current;
      final apple = track?.source is AppleTrack ? track!.source as AppleTrack : null;
      final ground = (track?.artwork?.backgroundColor ?? const Color(0xFF2A2A30)).asPlayerGround();
      return Scaffold(
        backgroundColor: ground,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(children: [
                if (track != null) ArtworkImage(mochyArtwork: track.artwork, size: 44, radius: AmTheme.radiusSmall),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(track?.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    Text(track?.artist ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Return to player',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                child: apple == null
                    ? const _Unavailable()
                    : LyricsView(track: apple, snapshot: s, onSeek: module.player.seek, fullScreen: true),
              ),
            ),
          ]),
        ),
      );
    });
  }
}
