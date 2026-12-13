import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../navigation.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/detail_header.dart';
import '../widgets/menus.dart';
import '../widgets/page.dart';
import '../widgets/rows.dart';
import '../widgets/shelves.dart';
import '../widgets/states.dart';

/// Album page with genuine Apple metadata: artwork, artist, genre, year,
/// catalogue audio formats, editorial notes, numbered track list with disc
/// headings and explicit badges, release info and related albums.
class AlbumScreen extends StatelessWidget {
  const AlbumScreen({super.key, required this.id, this.library = false, this.preview});

  final String id;
  final bool library;
  final AppleResource? preview;

  static Route<void> route(String id, {bool library = false, AppleResource? preview}) =>
      MaterialPageRoute(builder: (_) => AlbumScreen(id: id, library: library, preview: preview));

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    return AmScaffold(
      actions: [
        if (preview != null) IconButton(tooltip: 'More', icon: const Icon(Icons.more_horiz_rounded), onPressed: () => showResourceMenu(context, preview!)),
      ],
      body: AsyncView<AppleAlbum>(
        load: (_) => module.repository.album(id, library: library),
        loading: const TrackListSkeleton(),
        builder: (context, album, _) => _AlbumBody(album: album),
      ),
    );
  }
}

class _AlbumBody extends StatelessWidget {
  const _AlbumBody({required this.album});

  final AppleAlbum album;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final tracks = album.tracks;
    final multiDisc = tracks.map((e) => e.discNumber ?? 1).toSet().length > 1;
    final meta = [
      if (album.genreNames.isNotEmpty) album.genreNames.first,
      if (album.releaseDate != null) '${album.releaseDate!.year}',
    ].join(' · ');
    final rows = <Widget>[];
    int? disc;
    for (final tr in tracks) {
      if (multiDisc && tr.discNumber != disc) {
        disc = tr.discNumber;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 18, AmTheme.gutter, 6),
          child: Text('Disc ${disc ?? 1}', style: t.headline.copyWith(color: t.textSecondary)),
        ));
      }
      rows.add(TrackRow(
        track: tr,
        number: tr.trackNumber,
        showArtwork: false,
        onTap: () => PlaybackActions.playTracks(context, tracks, start: tr),
      ));
      rows.add(Divider(height: 1, indent: AmTheme.gutter + 38, color: t.separator));
    }
    final related = [
      for (final key in const ['other-versions', 'related-albums', 'appears-on'])
        if (album.views[key] case final v? when !v.isEmpty) v,
    ];
    final artistTap = album.artistIds.isNotEmpty && !album.isLibrary ? () => AmNavigation.openArtistId(context, album.artistIds.first) : null;
    return ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 150), children: [
      DetailHeader(
        artwork: album.artwork,
        title: album.name,
        subtitle: album.artistName,
        onSubtitle: artistTap,
        meta: meta.isEmpty ? null : meta,
        badges: [for (final v in album.audioVariants) ?audioVariantLabel(v)],
        description: album.notes,
        onPlay: tracks.isEmpty ? null : () => PlaybackActions.playTracks(context, tracks),
        onShuffle: tracks.isEmpty ? null : () => PlaybackActions.playTracks(context, tracks, shuffle: true),
      ),
      if (tracks.isEmpty)
        const MessageView(compact: true, icon: Icons.music_off_rounded, title: 'No songs available', message: 'This album has no songs available in your region.')
      else
        ...rows,
      Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 18, AmTheme.gutter, AmTheme.sectionGap),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (album.releaseDate != null) Text(MaterialLocalizations.of(context).formatFullDate(album.releaseDate!), style: t.footnote),
          Text('${tracks.length} song${tracks.length == 1 ? '' : 's'}, ${formatLongDuration(album.totalDuration)}', style: t.footnote),
          if (album.recordLabel != null) Text(album.recordLabel!, style: t.footnote),
          if (album.copyright != null) Text(album.copyright!, style: t.footnote),
        ]),
      ),
      for (final v in related)
        Padding(
          padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SectionHeader(title: v.title ?? 'More'),
            CardShelf(items: v.items),
          ]),
        ),
    ]);
  }
}
