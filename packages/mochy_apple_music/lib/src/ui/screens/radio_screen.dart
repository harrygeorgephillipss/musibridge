import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/artwork.dart';
import '../widgets/page.dart';
import '../widgets/shelves.dart';
import '../widgets/states.dart';

/// Apple Music radio: live stations from the catalogue and the user's recent
/// stations. Station playback is offered only when the bundled MusicKit SDK
/// supports it; otherwise the screen says so instead of showing dead buttons.
class RadioScreen extends StatelessWidget {
  const RadioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    final canPlay = module.provider.nativeCapabilities?.stationPlayback == true;
    return AmPage(title: 'Radio', slivers: [
      if (!canPlay)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, 20),
            child: _Notice(
              text: 'Apple’s MusicKit SDK for Android in this build can’t play radio stations, so stations are shown for '
                  'discovery only. Songs, albums and playlists play normally.',
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: AsyncView<List<AppleStation>>(
          load: (_) => module.api.liveRadio(),
          loading: const SizedBox(height: 260, child: ShelvesSkeleton(shelves: 1)),
          isEmpty: (s) => s.isEmpty,
          empty: const MessageView(compact: true, icon: Icons.radio_rounded, title: 'No live radio here', message: 'Apple Music live radio isn’t offered in your region.'),
          builder: (context, stations, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionHeader(eyebrow: 'Live', title: 'Apple Music Radio'),
            for (final s in stations) _StationHero(station: s, canPlay: canPlay),
            const SizedBox(height: AmTheme.sectionGap),
          ]),
        ),
      ),
      if (module.auth.isConnected)
        SliverToBoxAdapter(
          child: AsyncView<List<AppleStation>>(
            load: (_) => module.api.recentStations(),
            loading: const SizedBox.shrink(),
            builder: (context, stations, _) => stations.isEmpty
                ? const SizedBox.shrink()
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SectionHeader(title: 'Recently Played Stations'),
                    CardShelf(items: stations),
                  ]),
          ),
        ),
    ]);
  }
}

class _StationHero extends StatelessWidget {
  const _StationHero({required this.station, required this.canPlay});

  final AppleStation station;
  final bool canPlay;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final bg = station.artwork?.backgroundColor ?? t.surface;
    final fg = station.artwork?.textColor1 ?? t.textPrimary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, AmTheme.gap),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AmTheme.radiusLarge),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: canPlay ? () => PlaybackActions.playStation(context, station) : null,
          child: Row(children: [
            ArtworkImage(artwork: station.artwork, size: 120, radius: 0, fallbackIcon: Icons.radio_rounded),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (station.isLive) Text('LIVE', style: t.eyebrow.copyWith(color: fg.withValues(alpha: 0.8))),
                  Text(station.name, style: t.headline.copyWith(color: fg), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (station.notes != null)
                    Text(station.notes!, style: t.footnote.copyWith(color: fg.withValues(alpha: 0.75)), maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
            if (canPlay) Padding(padding: const EdgeInsets.only(right: 14), child: Icon(Icons.play_circle_fill_rounded, color: fg, size: 36)),
          ]),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(AmTheme.radiusCard)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, color: t.textSecondary, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: t.footnote)),
      ]),
    );
  }
}
