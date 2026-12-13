import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../repository/apple_music_repository.dart';
import '../theme/am_theme.dart';
import '../widgets/page.dart';
import '../widgets/rows.dart';
import '../widgets/shelves.dart';
import '../widgets/states.dart';
import '../widgets/actions.dart';
import 'resource_list_screen.dart';

/// Discovery from Apple's catalogue for the user's storefront: top charts,
/// regional charts, moods (Apple "activities") and genres.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  late Future<BrowseData> _future = AppleMusicScope.of(context).repository.browse();

  Future<void> _refresh() async {
    final f = AppleMusicScope.of(context).repository.browse(refresh: true);
    setState(() => _future = f);
    await f.then((_) {}, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BrowseData>(
      future: _future,
      builder: (context, snap) {
        final List<Widget> slivers;
        if (snap.hasError) {
          slivers = [SliverFillRemaining(hasScrollBody: false, child: ErrorView(error: snap.error!, onRetry: _refresh))];
        } else if (!snap.hasData) {
          slivers = const [SliverFillRemaining(child: ShelvesSkeleton())];
        } else {
          slivers = _content(context, snap.data!);
        }
        return AmPage(title: 'Browse', onRefresh: _refresh, slivers: slivers);
      },
    );
  }

  List<Widget> _content(BuildContext context, BrowseData d) {
    final songs = d.chart('songs');
    final albums = d.chart('albums');
    final playlists = d.chart('playlists');
    return [
      if (songs != null && songs.items.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SectionHeader(
                eyebrow: 'Top Charts',
                title: 'Top Songs',
                subtitle: songs.name,
                onSeeAll: () => Navigator.of(context).push(ChartScreen.route(songs)),
              ),
              TrackGridShelf(tracks: songs.items.whereType<AppleTrack>().toList()),
            ]),
          ),
        ),
      if (albums != null && albums.items.isNotEmpty)
        SliverToBoxAdapter(
          child: _shelf(context, 'Top Albums', albums.name, albums.items, onSeeAll: () => Navigator.of(context).push(ChartScreen.route(albums))),
        ),
      if (playlists != null && playlists.items.isNotEmpty)
        SliverToBoxAdapter(child: _shelf(context, 'Editorial Playlists', playlists.name, playlists.items)),
      for (final c in d.regionalCharts)
        if (c.items.isNotEmpty)
          SliverToBoxAdapter(
            child: _shelf(context, c.kind == 'cityCharts' ? 'City Charts' : 'Daily Top 100', c.name, c.items),
          ),
      if (d.moods.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionHeader(title: 'Moods & Moments')),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
              itemCount: d.moods.length,
              separatorBuilder: (_, _) => const SizedBox(width: AmTheme.gap),
              itemBuilder: (context, i) => _CategoryTile(
                label: d.moods[i].name,
                seed: d.moods[i].name,
                width: 180,
                onTap: () => Navigator.of(context).push(
                  ResourceListScreen.route(d.moods[i].name, d.moods[i].playlists),
                ),
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AmTheme.sectionGap)),
      ],
      if (d.featuredGenres.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionHeader(title: 'Browse by Category')),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: AmTheme.gap,
              crossAxisSpacing: AmTheme.gap,
              childAspectRatio: 1.55,
            ),
            itemCount: d.featuredGenres.length,
            itemBuilder: (context, i) {
              final g = d.featuredGenres[i];
              return _CategoryTile(label: g.name, seed: g.name, onTap: () => Navigator.of(context).push(GenreScreen.route(g)));
            },
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AmTheme.sectionGap)),
      ],
      if (d.genres.length > d.featuredGenres.length) ...[
        const SliverToBoxAdapter(child: SectionHeader(title: 'All Genres')),
        SliverList.builder(
          itemCount: d.genres.length,
          itemBuilder: (context, i) {
            final g = d.genres[i];
            final t = AmTheme.of(context);
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
              title: Text(g.name, style: t.body),
              trailing: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
              onTap: () => Navigator.of(context).push(GenreScreen.route(g)),
            );
          },
        ),
      ],
    ];
  }

  Widget _shelf(BuildContext context, String title, String? subtitle, List<AppleResource> items, {VoidCallback? onSeeAll}) => Padding(
        padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(title: title, subtitle: subtitle, onSeeAll: onSeeAll ?? () => Navigator.of(context).push(ResourceListScreen.route(title, items))),
          CardShelf(items: items),
        ]),
      );
}

/// Coloured category tile. Colour is derived deterministically from the name
/// (Apple's genre resources carry no artwork).
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.label, required this.seed, required this.onTap, this.width});

  final String label;
  final String seed;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final hue = (seed.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0xFFFFFF) % 360).toDouble();
    final a = HSLColor.fromAHSL(1, hue, 0.55, 0.42).toColor();
    final b = HSLColor.fromAHSL(1, (hue + 40) % 360, 0.6, 0.28).toColor();
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: width,
          padding: const EdgeInsets.all(14),
          alignment: Alignment.bottomLeft,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AmTheme.radiusCard),
            gradient: LinearGradient(colors: [a, b], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: ExcludeSemantics(
            child: Text(label, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
          ),
        ),
      ),
    );
  }
}

/// Charts for one genre in the storefront.
class GenreScreen extends StatelessWidget {
  const GenreScreen({super.key, required this.genre});

  final AppleGenre genre;

  static Route<void> route(AppleGenre g) => MaterialPageRoute(builder: (_) => GenreScreen(genre: g));

  @override
  Widget build(BuildContext context) {
    final repo = AppleMusicScope.of(context).repository;
    return AmScaffold(
      title: genre.name,
      body: AsyncView<List<AppleChart>>(
        load: (_) => repo.genreCharts(genre.id),
        isEmpty: (c) => c.every((x) => x.items.isEmpty),
        empty: MessageView(icon: Icons.library_music_outlined, title: 'Nothing here yet', message: 'Apple has no ${genre.name} charts in your region.'),
        builder: (context, charts, _) => ListView(padding: EdgeInsets.only(top: 8, bottom: MediaQuery.paddingOf(context).bottom + 150), children: [
          for (final c in charts)
            if (c.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SectionHeader(
                    title: switch (c.kind) { 'songs' => 'Top Songs', 'albums' => 'Top Albums', _ => 'Top Playlists' },
                    subtitle: c.name,
                    onSeeAll: () => Navigator.of(context).push(ChartScreen.route(c, genreId: genre.id)),
                  ),
                  if (c.kind == 'songs') TrackGridShelf(tracks: c.items.whereType<AppleTrack>().toList()) else CardShelf(items: c.items),
                ]),
              ),
        ]),
      ),
    );
  }
}

/// A full chart with numbered rows and pagination.
class ChartScreen extends StatefulWidget {
  const ChartScreen({super.key, required this.chart, this.genreId});

  final AppleChart chart;
  final String? genreId;

  static Route<void> route(AppleChart c, {String? genreId}) => MaterialPageRoute(builder: (_) => ChartScreen(chart: c, genreId: genreId));

  @override
  State<ChartScreen> createState() => _ChartScreenState();
}

class _ChartScreenState extends State<ChartScreen> {
  late final List<AppleResource> _items = [...widget.chart.items];
  late int? _next = widget.chart.nextOffset;
  bool _loading = false;
  Object? _error;

  Future<void> _more() async {
    if (_loading || _next == null) return;
    setState(() => _loading = true);
    try {
      final page = await AppleMusicScope.of(context).repository.chartPage(widget.chart.kind, offset: _next!, genreId: widget.genreId);
      final c = page.isEmpty ? null : page.first;
      setState(() {
        _items.addAll(c?.items ?? const []);
        _next = c?.nextOffset;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final tracks = _items.whereType<AppleTrack>().toList();
    return AmScaffold(
      title: widget.chart.name,
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 600) _more();
          return false;
        },
        child: ListView.builder(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 150),
          itemCount: _items.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              if (tracks.isEmpty) return const SizedBox(height: 8);
              return Padding(
                padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 8, AmTheme.gutter, 12),
                child: Row(children: [
                  Expanded(child: PillButton(label: 'Play', icon: Icons.play_arrow_rounded, filled: false, onPressed: () => PlaybackActions.playTracks(context, tracks))),
                  const SizedBox(width: 12),
                  Expanded(child: PillButton(label: 'Shuffle', icon: Icons.shuffle_rounded, filled: false, onPressed: () => PlaybackActions.playTracks(context, tracks, shuffle: true))),
                ]),
              );
            }
            if (i == _items.length + 1) {
              if (_error != null) return ErrorView(error: _error!, onRetry: _more, compact: true);
              return _next == null ? const SizedBox.shrink() : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
            }
            final r = _items[i - 1];
            if (r is AppleTrack) {
              return Row(children: [
                SizedBox(width: 44, child: Text('$i', textAlign: TextAlign.right, style: t.headline.copyWith(color: t.textSecondary))),
                Expanded(child: TrackRow(track: r, onTap: () => PlaybackActions.playTracks(context, tracks, start: r))),
              ]);
            }
            return ResourceRow(resource: r);
          },
        ),
      ),
    );
  }
}
