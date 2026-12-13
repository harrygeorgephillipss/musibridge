import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../navigation.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/artwork.dart';
import '../widgets/detail_header.dart';
import '../widgets/page.dart';
import '../widgets/rows.dart';
import '../widgets/shelves.dart';
import '../widgets/states.dart';
import 'resource_list_screen.dart';

/// Artist profile from Apple's artist views: top songs, latest release,
/// albums, singles, appears on, featured playlists, similar artists and notes.
class ArtistScreen extends StatelessWidget {
  const ArtistScreen({super.key, required this.id, this.preview});

  final String id;
  final AppleResource? preview;

  static Route<void> route(String id, {AppleResource? preview}) => MaterialPageRoute(builder: (_) => ArtistScreen(id: id, preview: preview));

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    final t = AmTheme.of(context);
    return Scaffold(
      backgroundColor: t.background,
      body: AsyncView<AppleArtist>(
        load: (_) => module.repository.artist(id),
        loading: const SafeArea(child: TrackListSkeleton()),
        builder: (context, artist, _) => _ArtistBody(artist: artist),
      ),
    );
  }
}

class _ArtistBody extends StatelessWidget {
  const _ArtistBody({required this.artist});

  final AppleArtist artist;

  static const _sections = [
    ('full-albums', 'Albums'),
    ('singles', 'Singles & EPs'),
    ('featured-playlists', 'Playlists'),
    ('appears-on-albums', 'Appears On'),
    ('similar-artists', 'Similar Artists'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final topSongs = artist.view('top-songs')?.items.whereType<AppleTrack>().toList() ?? const <AppleTrack>[];
    final latest = artist.view('latest-release')?.items.firstOrNull;
    final fg = artist.artwork?.textColor1 ?? Colors.white;
    return CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true,
        stretch: true,
        expandedHeight: width * 0.85,
        backgroundColor: t.background,
        foregroundColor: t.accent,
        surfaceTintColor: Colors.transparent,
        title: Text(artist.name, style: t.headline),
        flexibleSpace: FlexibleSpaceBar(
          collapseMode: CollapseMode.parallax,
          stretchModes: const [StretchMode.zoomBackground],
          background: Stack(fit: StackFit.expand, children: [
            ArtworkImage(artwork: artist.artwork, size: width, radius: 0, fallbackIcon: Icons.person_rounded),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black54], stops: [0.55, 1]),
              ),
            ),
            Positioned(
              left: AmTheme.gutter,
              right: 90,
              bottom: 18,
              child: Text(artist.name, maxLines: 2, style: t.largeTitle.copyWith(color: artist.artwork == null ? t.textPrimary : fg)),
            ),
            if (topSongs.isNotEmpty)
              Positioned(
                right: AmTheme.gutter,
                bottom: 14,
                child: Material(
                  color: t.accent,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Play ${artist.name}',
                    iconSize: 34,
                    onPressed: () => PlaybackActions.playTracks(context, topSongs),
                    icon: Icon(Icons.play_arrow_rounded, color: t.onAccent),
                  ),
                ),
              ),
          ]),
        ),
      ),
      if (topSongs.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SizedBox(height: 18)),
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Top Songs',
            onSeeAll: topSongs.length > 5 ? () => Navigator.of(context).push(ResourceListScreen.route('Top Songs', topSongs)) : null,
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
            child: PillButton(
              label: 'Shuffle',
              icon: Icons.shuffle_rounded,
              filled: false,
              expand: true,
              onPressed: () => PlaybackActions.playTracks(context, topSongs, shuffle: true),
            ),
          ),
        ),
        SliverList.builder(
          itemCount: topSongs.length.clamp(0, 5),
          itemBuilder: (context, i) => TrackRow(track: topSongs[i], showAlbum: true, onTap: () => PlaybackActions.playTracks(context, topSongs, start: topSongs[i])),
        ),
      ],
      if (latest != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AmTheme.gutter, AmTheme.sectionGap, AmTheme.gutter, 0),
            child: InkWell(
              onTap: () => AmNavigation.open(context, latest),
              child: Row(children: [
                ArtworkImage(artwork: latest.artwork, size: 110),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('LATEST RELEASE', style: t.eyebrow),
                    const SizedBox(height: 4),
                    if (latest is AppleAlbum && latest.releaseDate != null)
                      Text(MaterialLocalizations.of(context).formatMediumDate(latest.releaseDate!), style: t.footnote),
                    Text(latest.title, style: t.headline, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (latest is AppleAlbum) Text(latest.isSingle ? 'Single' : '${latest.trackCount ?? latest.tracks.length} songs', style: t.footnote),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: AmTheme.sectionGap)),
      for (final (key, title) in _sections)
        if (artist.view(key) case final v? when !v.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SectionHeader(title: v.title ?? title, onSeeAll: () => Navigator.of(context).push(ArtistViewScreen.route(artist, key, v.title ?? title))),
                CardShelf(items: v.items, cardWidth: key == 'similar-artists' ? 120 : 160),
              ]),
            ),
          ),
      if (artist.notes != null || artist.genreNames.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, AmTheme.sectionGap),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('About ${artist.name}', style: t.title2),
              const SizedBox(height: 10),
              if (artist.notes != null) ExpandableText(artist.notes!, lines: 5),
              if (artist.genreNames.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('GENRE', style: t.eyebrow),
                Text(artist.genreNames.join(', '), style: t.body),
              ],
            ]),
          ),
        ),
      SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 150)),
    ]);
  }
}

/// Every item in one artist view, paged from Apple.
class ArtistViewScreen extends StatefulWidget {
  const ArtistViewScreen({super.key, required this.artist, required this.view, required this.title});

  final AppleArtist artist;
  final String view;
  final String title;

  static Route<void> route(AppleArtist a, String view, String title) =>
      MaterialPageRoute(builder: (_) => ArtistViewScreen(artist: a, view: view, title: title));

  @override
  State<ArtistViewScreen> createState() => _ArtistViewScreenState();
}

class _ArtistViewScreenState extends State<ArtistViewScreen> {
  late final List<AppleResource> _items = [...?widget.artist.view(widget.view)?.items];
  late int? _next = widget.artist.view(widget.view)?.nextOffset;
  bool _loading = false;

  Future<void> _more() async {
    if (_loading || _next == null) return;
    setState(() => _loading = true);
    try {
      final s = await AppleMusicScope.of(context).repository.artistView(widget.artist.id, widget.view, _next!);
      if (mounted) {
        setState(() {
          _items.addAll(s.items);
          _next = s.nextOffset;
        });
      }
    } catch (_) {
      if (mounted) showAmSnack(context, 'Couldn’t load more.');
      _next = null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _more());
  }

  @override
  Widget build(BuildContext context) {
    return AmScaffold(
      title: widget.title,
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 600) _more();
          return false;
        },
        child: ListView.builder(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 150),
          itemCount: _items.length + (_next == null ? 0 : 1),
          itemBuilder: (context, i) => i == _items.length
              ? const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
              : ResourceRow(resource: _items[i]),
        ),
      ),
    );
  }
}

/// A library artist with no catalogue match (e.g. uploads): their library albums.
class LibraryArtistScreen extends StatelessWidget {
  const LibraryArtistScreen({super.key, required this.artist});

  final AppleArtist artist;

  static Route<void> route(AppleArtist a) => MaterialPageRoute(builder: (_) => LibraryArtistScreen(artist: a));

  @override
  Widget build(BuildContext context) {
    final api = AppleMusicScope.of(context).api;
    return AmScaffold(
      title: artist.name,
      body: AsyncView<ApplePage<AppleResource>>(
        load: (_) => api.libraryArtistAlbums(artist.id),
        loading: const TrackListSkeleton(),
        isEmpty: (p) => p.items.isEmpty,
        empty: const MessageView(icon: Icons.album_outlined, title: 'No albums in your library'),
        builder: (context, page, _) => ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 150),
          children: [for (final r in page.items) ResourceRow(resource: r)],
        ),
      ),
    );
  }
}
