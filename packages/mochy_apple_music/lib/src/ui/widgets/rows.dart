import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../engine/playback_models.dart';
import '../navigation.dart';
import '../theme/am_theme.dart';
import 'artwork.dart';
import 'menus.dart';
import 'states.dart';

/// Rebuilds when the unified player changes.
class PlayerBuilder extends StatelessWidget {
  const PlayerBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, PlayerSnapshot snapshot) builder;

  @override
  Widget build(BuildContext context) {
    final player = AppleMusicScope.of(context).player;
    return ListenableBuilder(listenable: player, builder: (context, _) => builder(context, player.snapshot));
  }
}

/// Animated equaliser bars marking the playing row.
class NowPlayingBars extends StatefulWidget {
  const NowPlayingBars({super.key, required this.playing, this.color, this.size = 14});

  final bool playing;
  final Color? color;
  final double size;

  @override
  State<NowPlayingBars> createState() => _NowPlayingBarsState();
}

class _NowPlayingBarsState extends State<NowPlayingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(NowPlayingBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) _c.repeat();
    if (!widget.playing) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AmTheme.of(context).accent;
    return Semantics(
      label: widget.playing ? 'Now playing' : 'Paused',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => SizedBox.square(
          dimension: widget.size,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var i = 0; i < 4; i++)
              Container(
                width: widget.size / 6,
                height: widget.size * (widget.playing ? 0.25 + 0.75 * (0.5 + 0.5 * math.sin((_c.value * 2 * math.pi) + i * 1.7)).abs() : 0.3),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// A song row. Shows artwork or a track number, explicit badge, playing state
/// and an overflow menu.
class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.onTap,
    this.number,
    this.showArtwork = true,
    this.showAlbum = false,
    this.dense = false,
  });

  final AppleTrack track;
  final VoidCallback onTap;
  final int? number;
  final bool showArtwork;
  final bool showAlbum;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final disabled = !track.isPlayable;
    return PlayerBuilder(builder: (context, s) {
      final isCurrent = s.current?.id == (track.catalogId ?? track.id) && s.providerId == 'apple_music';
      final leadingSize = dense ? 44.0 : 50.0;
      Widget leading;
      if (showArtwork) {
        leading = Stack(alignment: Alignment.center, children: [
          ArtworkImage(artwork: track.artwork, size: leadingSize, radius: AmTheme.radiusSmall),
          if (isCurrent)
            Container(
              width: leadingSize,
              height: leadingSize,
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(AmTheme.radiusSmall)),
              child: Center(child: NowPlayingBars(playing: s.isPlaying, color: Colors.white)),
            ),
        ]);
      } else {
        leading = SizedBox(
          width: 28,
          child: Center(
            child: isCurrent
                ? NowPlayingBars(playing: s.isPlaying)
                : Text('${number ?? ''}', style: t.subhead.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        );
      }
      final subtitle = showAlbum && track.albumName != null ? '${track.artistName} · ${track.albumName}' : track.artistName;
      return Opacity(
        opacity: disabled ? 0.45 : 1,
        child: InkWell(
          onTap: disabled ? null : onTap,
          onLongPress: () => showResourceMenu(context, track),
          child: Padding(
            padding: EdgeInsets.fromLTRB(AmTheme.gutter, dense ? 6 : 8, 4, dense ? 6 : 8),
            child: Row(children: [
              leading,
              SizedBox(width: showArtwork ? 14 : 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Flexible(
                      child: Text(track.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: t.callout.copyWith(color: isCurrent ? t.accent : t.textPrimary)),
                    ),
                    if (track.isExplicit) const ExplicitBadge(),
                  ]),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.footnote),
                  ],
                ]),
              ),
              IconButton(
                tooltip: 'More',
                icon: Icon(Icons.more_horiz_rounded, color: t.textSecondary),
                onPressed: () => showResourceMenu(context, track),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

/// Square card for albums, playlists and stations; circle for artists.
class ResourceCard extends StatelessWidget {
  const ResourceCard({super.key, required this.resource, this.width = 160, this.showSubtitle = true});

  final AppleResource resource;
  final double width;
  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final isArtist = resource is AppleArtist;
    final subtitle = switch (resource) {
      AppleAlbum(:final artistName, :final isSingle) => isSingle ? '$artistName · Single' : artistName,
      AppleTrack(:final artistName) => artistName,
      final r => r.subtitle,
    };
    return Semantics(
      button: true,
      label: '${resource.title}${subtitle == null ? '' : ', $subtitle'}',
      child: GestureDetector(
        onTap: () => AmNavigation.open(context, resource),
        onLongPress: () => showResourceMenu(context, resource),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          child: Column(crossAxisAlignment: isArtist ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
            ArtworkImage(
              artwork: resource.artwork,
              size: width,
              circle: isArtist,
              fallbackIcon: switch (resource) {
                AppleArtist() => Icons.person_rounded,
                ApplePlaylist() => Icons.queue_music_rounded,
                AppleStation() => Icons.radio_rounded,
                _ => Icons.album_rounded,
              },
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Text(resource.title,
                  maxLines: isArtist ? 2 : 1,
                  textAlign: isArtist ? TextAlign.center : TextAlign.start,
                  overflow: TextOverflow.ellipsis,
                  style: t.callout),
            ),
            if (showSubtitle && subtitle != null && !isArtist)
              ExcludeSemantics(child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.footnote)),
          ]),
        ),
      ),
    );
  }
}

/// Generic list row for library lists (albums, artists, playlists).
class ResourceRow extends StatelessWidget {
  const ResourceRow({super.key, required this.resource, this.onTap});

  final AppleResource resource;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final isArtist = resource is AppleArtist;
    return InkWell(
      onTap: onTap ?? () => AmNavigation.open(context, resource),
      onLongPress: () => showResourceMenu(context, resource),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter, vertical: 8),
        child: Row(children: [
          ArtworkImage(artwork: resource.artwork, size: isArtist ? 54 : 64, circle: isArtist, radius: AmTheme.radiusSmall,
              fallbackIcon: isArtist ? Icons.person_rounded : Icons.album_rounded),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(resource.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.callout),
              if (resource.subtitle != null) Text(resource.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.footnote),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: t.textTertiary),
        ]),
      ),
    );
  }
}
