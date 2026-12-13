import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../auth/apple_music_auth.dart';
import '../../repository/apple_music_repository.dart';
import '../theme/am_theme.dart';
import '../widgets/page.dart';
import '../widgets/shelves.dart';
import '../widgets/states.dart';
import 'account_screen.dart';
import 'connect_screen.dart';

/// Personalised home: Apple's recommendations, continue listening, recently
/// played, favourites, recently added, artists, similar artists, recent radio
/// and what's trending in the user's storefront.
class ListenNowScreen extends StatelessWidget {
  const ListenNowScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final module = AppleMusicScope.of(context);
    return ListenableBuilder(
      listenable: module.auth,
      builder: (context, _) {
        final auth = module.auth;
        final account = IconButton(
          tooltip: 'Apple Music account',
          onPressed: () => Navigator.of(context, rootNavigator: true).push(AccountScreen.route()),
          icon: Icon(Icons.account_circle_outlined, color: AmTheme.of(context).accent, size: 30),
        );
        if (auth.connection == AppleMusicConnection.checking) {
          return AmPage(title: 'Listen Now', actions: [account], slivers: const [SliverFillRemaining(child: ShelvesSkeleton())]);
        }
        if (!auth.isConnected) {
          return _Guest(account: account, reconnect: auth.connection == AppleMusicConnection.reconnectRequired);
        }
        return _Personal(key: ValueKey(auth.storefront), account: account);
      },
    );
  }
}

class _Personal extends StatefulWidget {
  const _Personal({super.key, required this.account});
  final Widget account;

  @override
  State<_Personal> createState() => _PersonalState();
}

class _PersonalState extends State<_Personal> {
  late Future<List<MusicShelf>> _future = AppleMusicScope.of(context).repository.listenNow();

  Future<void> _refresh() async {
    final f = AppleMusicScope.of(context).repository.listenNow(refresh: true);
    setState(() => _future = f);
    await f.catchError((Object _) => <MusicShelf>[]);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MusicShelf>>(
      future: _future,
      builder: (context, snap) {
        final List<Widget> slivers;
        if (snap.hasError) {
          slivers = [SliverFillRemaining(hasScrollBody: false, child: ErrorView(error: snap.error!, onRetry: _refresh))];
        } else if (!snap.hasData) {
          slivers = const [SliverFillRemaining(child: ShelvesSkeleton())];
        } else if (snap.data!.isEmpty) {
          slivers = const [
            SliverFillRemaining(
              hasScrollBody: false,
              child: MessageView(
                icon: Icons.headphones_rounded,
                title: 'Start listening',
                message: 'Play some music and your recommendations will appear here.',
              ),
            ),
          ];
        } else {
          slivers = [
            SliverList.builder(itemCount: snap.data!.length, itemBuilder: (context, i) => ShelfView(shelf: snap.data![i])),
          ];
        }
        return AmPage(title: 'Listen Now', actions: [widget.account], onRefresh: _refresh, slivers: slivers);
      },
    );
  }
}

/// Not connected: invite to connect, and still show real catalogue content.
class _Guest extends StatelessWidget {
  const _Guest({required this.account, required this.reconnect});

  final Widget account;
  final bool reconnect;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final repo = AppleMusicScope.of(context).repository;
    return AmPage(title: 'Listen Now', actions: [account], slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 8, AmTheme.gutter, AmTheme.sectionGap),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AmTheme.radiusLarge + 4),
              gradient: LinearGradient(colors: [t.accent, t.accent.darken(0.18)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.music_note_rounded, color: t.onAccent, size: 34),
              const SizedBox(height: 12),
              Text(reconnect ? 'Reconnect Apple Music' : 'Your music, in Mochy', style: t.title2.copyWith(color: t.onAccent)),
              const SizedBox(height: 6),
              Text(
                reconnect
                    ? 'Your Apple Music connection expired or was revoked. Reconnect to bring back your library and recommendations.'
                    : 'Connect your Apple Music subscription to play full songs, see your library and get recommendations made for you.',
                style: t.subhead.copyWith(color: t.onAccent.withValues(alpha: 0.85)),
              ),
              const SizedBox(height: 18),
              Material(
                color: t.onAccent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context, rootNavigator: true).push(ConnectScreen.route()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Text(reconnect ? 'Reconnect' : 'Connect Apple Music', style: t.headline.copyWith(color: t.accent)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: AsyncView<BrowseData>(
          load: (refresh) => repo.browse(refresh: refresh),
          builder: (context, data, _) => Column(children: [
            for (final c in data.charts.where((c) => c.kind != 'cityCharts' && c.kind != 'dailyGlobalTopCharts'))
              ShelfView(
                shelf: MusicShelf(
                  id: 'guest:${c.kind}',
                  title: switch (c.kind) { 'songs' => 'Trending Songs', 'albums' => 'Trending Albums', _ => 'Popular Playlists' },
                  subtitle: c.name,
                  items: c.items,
                  style: c.kind == 'songs' ? ShelfStyle.tracks : ShelfStyle.cards,
                ),
              ),
            if (data.moods.isNotEmpty)
              ShelfView(
                shelf: MusicShelf(
                  id: 'guest:moods',
                  title: 'Playlists for Every Mood',
                  items: [for (final m in data.moods) ...m.playlists.take(2)],
                ),
              ),
          ]),
        ),
      ),
    ]);
  }
}

