import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../repository/apple_music_repository.dart';
import '../navigation.dart';
import '../theme/am_theme.dart';
import 'actions.dart';
import 'artwork.dart';
import 'rows.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.subtitle, this.onSeeAll, this.eyebrow});

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return Semantics(
      header: true,
      child: InkWell(
        onTap: onSeeAll,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter - 4, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (eyebrow != null) Text(eyebrow!.toUpperCase(), style: t.eyebrow),
                Text(title, style: t.title2, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: t.subhead, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ),
            if (onSeeAll != null) Icon(Icons.chevron_right_rounded, color: t.textSecondary, semanticLabel: 'See all'),
          ]),
        ),
      ),
    );
  }
}

/// Renders a [MusicShelf] in its style.
class ShelfView extends StatelessWidget {
  const ShelfView({super.key, required this.shelf});

  final MusicShelf shelf;

  @override
  Widget build(BuildContext context) {
    final header = SectionHeader(
      title: shelf.title,
      subtitle: shelf.subtitle,
      onSeeAll: shelf.items.length > 4 ? () => AmNavigation.openList(context, shelf.title, shelf.items) : null,
    );
    final body = switch (shelf.style) {
      ShelfStyle.hero => HeroShelf(items: shelf.items),
      ShelfStyle.tracks => TrackGridShelf(tracks: shelf.items.whereType<AppleTrack>().toList()),
      ShelfStyle.artists => CardShelf(items: shelf.items, cardWidth: 120),
      ShelfStyle.cards => CardShelf(items: shelf.items),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [header, body]),
    );
  }
}

/// Horizontal artwork carousel.
class CardShelf extends StatelessWidget {
  const CardShelf({super.key, required this.items, this.cardWidth = 160});

  final List<AppleResource> items;
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final height = cardWidth + (items.isNotEmpty && items.first is AppleArtist ? 52 : 50);
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: AmTheme.gap + 2),
        itemBuilder: (context, i) => ResourceCard(resource: items[i], width: cardWidth),
      ),
    );
  }
}

/// Apple-style paged columns of four song rows.
class TrackGridShelf extends StatelessWidget {
  const TrackGridShelf({super.key, required this.tracks});

  final List<AppleTrack> tracks;

  @override
  Widget build(BuildContext context) {
    const rows = 4;
    final columns = (tracks.length / rows).ceil();
    final width = MediaQuery.sizeOf(context).width - AmTheme.gutter * 2 - 24;
    return SizedBox(
      height: rows * 64.0,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(right: AmTheme.gutter),
        itemCount: columns,
        itemBuilder: (context, c) => SizedBox(
          width: width + AmTheme.gutter,
          child: Column(children: [
            for (var r = 0; r < rows && c * rows + r < tracks.length; r++)
              SizedBox(
                height: 64,
                child: TrackRow(
                  dense: true,
                  track: tracks[c * rows + r],
                  onTap: () => PlaybackActions.playTracks(context, tracks, start: tracks[c * rows + r]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Large editorial cards with artwork-coloured captions.
class HeroShelf extends StatelessWidget {
  const HeroShelf({super.key, required this.items});

  final List<AppleResource> items;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width - AmTheme.gutter * 2).clamp(240.0, 420.0) * 0.86;
    return SizedBox(
      height: width + 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: AmTheme.gap),
        itemBuilder: (context, i) => _HeroCard(resource: items[i], width: width),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.resource, required this.width});

  final AppleResource resource;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final bg = resource.artwork?.backgroundColor ?? t.surface;
    final fg = resource.artwork?.textColor1 ?? t.textPrimary;
    final fg2 = resource.artwork?.textColor2 ?? t.textSecondary;
    return Semantics(
      button: true,
      label: resource.title,
      child: GestureDetector(
        onTap: () => AmNavigation.open(context, resource),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AmTheme.radiusLarge),
          child: ColoredBox(
            color: bg,
            child: SizedBox(
              width: width,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ArtworkImage(artwork: resource.artwork, size: width, radius: 0),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(resource.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.headline.copyWith(color: fg)),
                      if (resource.subtitle != null)
                        Text(resource.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.footnote.copyWith(color: fg2)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
