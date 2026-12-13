import 'dart:async';

import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../repository/apple_music_repository.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/menus.dart';
import '../widgets/page.dart';
import '../widgets/rows.dart';
import '../widgets/shelves.dart';
import '../widgets/states.dart';
import 'connect_screen.dart';

/// The user's Apple Music library.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  static const _entries = [
    (type: 'playlists', label: 'Playlists', icon: Icons.queue_music_rounded),
    (type: 'artists', label: 'Artists', icon: Icons.mic_external_on_rounded),
    (type: 'albums', label: 'Albums', icon: Icons.album_rounded),
    (type: 'songs', label: 'Songs', icon: Icons.music_note_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    final t = AmTheme.of(context);
    return ListenableBuilder(
      listenable: module.auth,
      builder: (context, _) {
        if (!module.auth.isConnected) {
          return AmPage(title: 'Library', slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: MessageView(
                icon: Icons.library_music_outlined,
                title: 'Your library lives here',
                message: 'Connect Apple Music to see your playlists, artists, albums and songs.',
                actionLabel: 'Connect Apple Music',
                onAction: () => Navigator.of(context, rootNavigator: true).push(ConnectScreen.route()),
              ),
            ),
          ]);
        }
        return AmPage(
          title: 'Library',
          actions: [
            IconButton(
              tooltip: 'New Playlist',
              icon: Icon(Icons.add_rounded, color: t.accent),
              onPressed: () => showCreatePlaylistSheet(context),
            ),
          ],
          onRefresh: () async => module.repository.clearPersonal(),
          slivers: [
            SliverList.list(children: [
              for (final e in _entries) ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
                  leading: Icon(e.icon, color: t.accent),
                  title: Text(e.label, style: t.title3.copyWith(fontWeight: FontWeight.w500)),
                  trailing: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
                  onTap: () => Navigator.of(context).push(LibraryListScreen.route(e.type, e.label)),
                ),
                Divider(height: 1, indent: AmTheme.gutter + 56, color: t.separator),
              ],
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
                leading: Icon(Icons.history_rounded, color: t.accent),
                title: Text('Recently Played', style: t.title3.copyWith(fontWeight: FontWeight.w500)),
                trailing: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
                onTap: () => Navigator.of(context).push(RecentlyPlayedScreen.route()),
              ),
              const SizedBox(height: 28),
            ]),
            SliverToBoxAdapter(
              child: AsyncView<List<AppleResource>>(
                load: (_) => module.repository.heavyRotation(),
                loading: const SizedBox.shrink(),
                builder: (context, items, _) => items.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: AmTheme.sectionGap),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const SectionHeader(title: 'Favourites', subtitle: 'In heavy rotation'),
                          CardShelf(items: items),
                        ]),
                      ),
              ),
            ),
            SliverToBoxAdapter(
              child: AsyncView<List<AppleResource>>(
                load: (_) => module.repository.recentlyAdded(),
                loading: const ShelvesSkeleton(shelves: 1),
                isEmpty: (r) => r.isEmpty,
                empty: const MessageView(compact: true, icon: Icons.add_circle_outline_rounded, title: 'Nothing added yet', message: 'Add songs and albums from any menu.'),
                builder: (context, items, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SectionHeader(title: 'Recently Added'),
                  CardShelf(items: items),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Paged library list with sorting, in-list filtering and library search.
class LibraryListScreen extends StatefulWidget {
  const LibraryListScreen({super.key, required this.type, required this.label});

  final String type;
  final String label;

  static Route<void> route(String type, String label) => MaterialPageRoute(builder: (_) => LibraryListScreen(type: type, label: label));

  @override
  State<LibraryListScreen> createState() => _LibraryListScreenState();
}

class _LibraryListScreenState extends State<LibraryListScreen> {
  final List<AppleLibraryItem> _items = [];
  int? _next = 0;
  bool _loading = false;
  Object? _error;
  LibrarySort _sort = LibrarySort.recentlyAdded;
  String _filter = '';
  List<AppleResource>? _remote;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _more());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _more() async {
    if (_loading || _next == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await AppleMusicScope.of(context).repository.libraryPage(widget.type, _next!);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _next = page.nextOffset;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reload() async {
    AppleMusicScope.of(context).repository.clearPersonal();
    setState(() {
      _items.clear();
      _next = 0;
    });
    await _more();
  }

  /// Filters what is loaded immediately; when the library has more pages than
  /// are loaded, also asks Apple's library search so results are complete.
  void _onFilter(String q) {
    setState(() {
      _filter = q;
      _remote = null;
    });
    _debounce?.cancel();
    if (q.trim().length < 2 || _next == null) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await AppleMusicScope.of(context).api.searchLibrary(q.trim());
        final list = switch (widget.type) {
          'songs' => r.songs.items,
          'albums' => r.albums.items,
          'artists' => r.artists.items,
          _ => r.playlists.items,
        };
        if (mounted && _filter == q) setState(() => _remote = list);
      } catch (_) {
        // Local filter still shows what is loaded.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final visible = _remote != null
        ? [for (final r in _remote!) AppleLibraryItem(resource: r)]
        : AppleMusicRepository.sortLibrary(AppleMusicRepository.filterLibrary(_items, _filter), _sort);
    final tracks = visible.map((i) => i.resource).whereType<AppleTrack>().toList();
    return AmScaffold(
      title: widget.label,
      actions: [
        PopupMenuButton<LibrarySort>(
          tooltip: 'Sort',
          icon: const Icon(Icons.sort_rounded),
          initialValue: _sort,
          onSelected: (s) => setState(() => _sort = s),
          itemBuilder: (_) => const [
            PopupMenuItem(value: LibrarySort.recentlyAdded, child: Text('Recently Added')),
            PopupMenuItem(value: LibrarySort.title, child: Text('Title')),
            PopupMenuItem(value: LibrarySort.artist, child: Text('Artist')),
          ],
        ),
      ],
      body: RefreshIndicator(
        onRefresh: _reload,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 800 && _filter.isEmpty) _more();
            return false;
          },
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 150),
            itemCount: visible.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 4, AmTheme.gutter, 8),
                  child: Column(children: [
                    TextField(
                      onChanged: _onFilter,
                      decoration: InputDecoration(
                        hintText: 'Find in ${widget.label}',
                        prefixIcon: Icon(Icons.search_rounded, color: t.textTertiary),
                        filled: true,
                        fillColor: t.surface,
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                    if (widget.type == 'songs' && tracks.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: PillButton(label: 'Play', icon: Icons.play_arrow_rounded, filled: false, onPressed: () => PlaybackActions.playTracks(context, tracks))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PillButton(label: 'Shuffle', icon: Icons.shuffle_rounded, filled: false, onPressed: () => PlaybackActions.playTracks(context, tracks, shuffle: true)),
                        ),
                      ]),
                    ],
                  ]),
                );
              }
              if (i == visible.length + 1) {
                if (_error != null) return ErrorView(error: _error!, onRetry: _more, compact: true);
                if (_loading) return _items.isEmpty ? const TrackListSkeleton() : const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
                if (visible.isEmpty) {
                  return MessageView(
                    compact: true,
                    icon: Icons.library_music_outlined,
                    title: _filter.isEmpty ? 'No ${widget.label.toLowerCase()} yet' : 'No matches',
                  );
                }
                return const SizedBox.shrink();
              }
              final r = visible[i - 1].resource;
              if (r is AppleTrack) {
                return TrackRow(track: r, showAlbum: true, onTap: () => PlaybackActions.playTracks(context, tracks, start: r));
              }
              return ResourceRow(resource: r);
            },
          ),
        ),
      ),
    );
  }
}

class RecentlyPlayedScreen extends StatelessWidget {
  const RecentlyPlayedScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const RecentlyPlayedScreen());

  @override
  Widget build(BuildContext context) {
    final repo = AppleMusicScope.of(context).repository;
    return AmScaffold(
      title: 'Recently Played',
      body: AsyncView<(List<AppleResource>, List<AppleTrack>)>(
        load: (_) async => (await repo.recentlyPlayed(), await repo.recentTracks()),
        loading: const TrackListSkeleton(),
        isEmpty: (d) => d.$1.isEmpty && d.$2.isEmpty,
        empty: const MessageView(icon: Icons.history_rounded, title: 'Nothing played yet', message: 'Music you play on Apple Music shows up here.'),
        builder: (context, d, refresh) => RefreshIndicator(
          onRefresh: refresh,
          child: ListView(padding: EdgeInsets.only(top: 8, bottom: MediaQuery.paddingOf(context).bottom + 150), children: [
            if (d.$1.isNotEmpty) ...[
              const SectionHeader(title: 'Albums, Playlists & Stations'),
              CardShelf(items: d.$1),
              const SizedBox(height: AmTheme.sectionGap),
            ],
            if (d.$2.isNotEmpty) ...[
              const SectionHeader(title: 'Songs'),
              for (final tr in d.$2) TrackRow(track: tr, showAlbum: true, onTap: () => PlaybackActions.playTracks(context, d.$2, start: tr)),
            ],
          ]),
        ),
      ),
    );
  }
}
