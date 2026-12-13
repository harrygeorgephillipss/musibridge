import 'package:collection/collection.dart';

import '../data/apple_music_api.dart';
import '../data/errors.dart';
import '../domain/models.dart';
import 'memo_cache.dart';

enum ShelfStyle { cards, tracks, artists, hero }

/// One horizontal shelf on Listen Now / Browse.
class MusicShelf {
  const MusicShelf({required this.id, required this.title, required this.items, this.subtitle, this.style = ShelfStyle.cards});

  final String id;
  final String title;
  final String? subtitle;
  final List<AppleResource> items;
  final ShelfStyle style;
}

class BrowseData {
  const BrowseData({
    required this.charts,
    required this.genres,
    required this.featuredGenres,
    required this.moods,
    required this.liveRadio,
  });

  final List<AppleChart> charts;
  final List<AppleGenre> genres;

  /// Genres from this storefront matching Mochy's highlighted categories, in order.
  final List<AppleGenre> featuredGenres;
  final List<AppleActivity> moods;
  final List<AppleStation> liveRadio;

  AppleChart? chart(String kind) => charts.firstWhereOrNull((c) => c.kind == kind);
  List<AppleChart> get regionalCharts =>
      charts.where((c) => c.kind == 'cityCharts' || c.kind == 'dailyGlobalTopCharts').toList();
}

enum LibrarySort { recentlyAdded, title, artist }

/// Read model for the whole module: composes API calls into screen-sized data
/// and memoises them in memory.
class AppleMusicRepository {
  AppleMusicRepository(this.api);

  final AppleMusicApi api;
  final MemoCache _cache = MemoCache();

  static const _catalogTtl = Duration(minutes: 30);
  static const _personalTtl = Duration(minutes: 3);

  /// Categories Mochy highlights in Browse, matched against the storefront's
  /// real genre list by name. A category that Apple doesn't offer in the
  /// storefront is simply not shown.
  static const featuredGenreNames = [
    'Indian',
    'Bollywood',
    'Hindi',
    'Malayalam',
    'Tamil',
    'Telugu',
    'Punjabi',
    'Indian Pop',
    'Pop',
    'Classical',
    'Indie',
    'Alternative',
    'Electronic',
    'Dance',
    'Hip-Hop/Rap',
    'Rock',
    'Jazz',
    'R&B/Soul',
    'Instrumental',
    'Devotional & Spiritual',
    'K-Pop',
    'Latin',
    'Country',
  ];

  void clearPersonal() => _cache.invalidate((k) => k.startsWith('me:'));
  void clearAll() => _cache.clear();

  // ───────────────────────── Listen Now ─────────────────────────

  /// Builds Listen Now from the user's real Apple Music data. Each shelf loads
  /// independently; a shelf that fails or comes back empty is left out.
  Future<List<MusicShelf>> listenNow({bool refresh = false}) =>
      _cache.get('me:listenNow', _personalTtl, () => _buildListenNow(), refresh: refresh);

  Future<List<MusicShelf>> _buildListenNow() async {
    final results = await Future.wait<Object?>([
      _soft(api.recommendations()),
      _soft(api.recentTracks()),
      _soft(api.recentlyPlayed()),
      _soft(api.heavyRotation()),
      _soft(api.recentlyAdded()),
      _soft(api.library('artists', limit: 25)),
      _soft(api.recentStations()),
      _soft(api.charts(types: const ['songs', 'albums'], limit: 20)),
    ]);
    // If Apple rejected the user token, surface that instead of an empty page.
    final authError = results.whereType<AppleMusicException>().firstWhereOrNull((e) => e.needsReconnect);
    if (authError != null) throw authError;

    final shelves = <MusicShelf>[];
    void add(MusicShelf s) {
      if (s.items.isNotEmpty) shelves.add(s);
    }

    final recs = results[0] is List<AppleRecommendation> ? results[0] as List<AppleRecommendation> : const <AppleRecommendation>[];
    if (recs.isNotEmpty) {
      add(MusicShelf(id: 'rec:${recs.first.id}', title: recs.first.title, subtitle: recs.first.reason, items: recs.first.items, style: ShelfStyle.hero));
    }
    if (results[1] case final List<AppleTrack> t) {
      add(MusicShelf(id: 'continue', title: 'Continue Listening', items: t, style: ShelfStyle.tracks));
    }
    if (results[2] case final List<AppleResource> r) add(MusicShelf(id: 'recent', title: 'Recently Played', items: r));
    for (final rec in recs.skip(1)) {
      add(MusicShelf(id: 'rec:${rec.id}', title: rec.title, subtitle: rec.reason, items: rec.items));
    }
    final heavy = results[3] is List<AppleResource> ? results[3] as List<AppleResource> : const <AppleResource>[];
    add(MusicShelf(id: 'heavy', title: 'Your Favourites', subtitle: 'In heavy rotation', items: heavy));
    if (results[4] case final List<AppleResource> r) add(MusicShelf(id: 'added', title: 'Recently Added', items: r));
    if (results[5] case final ApplePage<AppleLibraryItem> p) {
      add(MusicShelf(
        id: 'artists',
        title: 'Artists You Love',
        subtitle: 'From your library',
        items: [for (final i in p.items) i.resource],
        style: ShelfStyle.artists,
      ));
    }

    // "Similar Artists" for the artist behind the user's top heavy-rotation album.
    final topAlbum = heavy.whereType<AppleAlbum>().firstWhereOrNull((a) => !a.isLibrary);
    if (topAlbum != null) {
      final similar = await _soft(_similarToAlbumArtist(topAlbum.id));
      if (similar case final MusicShelf s) add(s);
    }
    if (results[6] case final List<AppleStation> st) add(MusicShelf(id: 'stations', title: 'Recent Radio', items: st));
    if (results[7] case final List<AppleChart> charts) {
      for (final c in charts) {
        add(MusicShelf(
          id: 'trending:${c.chart}:${c.kind}',
          title: c.kind == 'songs' ? 'Trending Songs' : 'Trending Albums',
          subtitle: c.name,
          items: c.items,
          style: c.kind == 'songs' ? ShelfStyle.tracks : ShelfStyle.cards,
        ));
      }
    }
    return shelves;
  }

  Future<MusicShelf?> _similarToAlbumArtist(String albumId) async {
    final album = await this.album(albumId);
    if (album.artistIds.isEmpty) return null;
    final artist = await this.artist(album.artistIds.first);
    final similar = artist.view('similar-artists');
    if (similar == null || similar.isEmpty) return null;
    return MusicShelf(
      id: 'similar:${artist.id}',
      title: 'Similar to ${artist.name}',
      items: similar.items,
      style: ShelfStyle.artists,
    );
  }

  /// Returns the value, or the AppleMusicException (as a value) so one failed
  /// shelf does not take down the page.
  static Future<Object?> _soft(Future<Object?> f) async {
    try {
      return await f;
    } on AppleMusicException catch (e) {
      return e;
    }
  }

  // ───────────────────────── Browse ─────────────────────────

  Future<BrowseData> browse({bool refresh = false}) =>
      _cache.get('${api.storefront}:browse', _catalogTtl, () async {
        final r = await Future.wait<Object?>([
          api.charts(limit: 25, includeRegional: true),
          _soft(api.genres()),
          _soft(api.activities()),
          _soft(api.liveRadio()),
        ]);
        final genres = r[1] is List<AppleGenre> ? r[1] as List<AppleGenre> : const <AppleGenre>[];
        final byName = {for (final g in genres) g.name.toLowerCase(): g};
        return BrowseData(
          charts: r[0] as List<AppleChart>,
          genres: genres,
          featuredGenres: [for (final n in featuredGenreNames) ?byName[n.toLowerCase()]],
          moods: r[2] is List<AppleActivity> ? r[2] as List<AppleActivity> : const [],
          liveRadio: r[3] is List<AppleStation> ? r[3] as List<AppleStation> : const [],
        );
      }, refresh: refresh);

  Future<List<AppleChart>> genreCharts(String genreId) =>
      _cache.get('${api.storefront}:genre:$genreId', _catalogTtl, () => api.charts(genreId: genreId, limit: 30));

  Future<List<AppleChart>> chartPage(String kind, {required int offset, String? genreId}) =>
      api.charts(types: [kind], genreId: genreId, offset: offset, limit: 50);

  // ───────────────────────── Details ─────────────────────────

  Future<AppleAlbum> album(String id, {bool library = false}) => _cache.get(
        library ? 'me:album:$id' : '${api.storefront}:album:$id',
        library ? _personalTtl : _catalogTtl,
        () async {
          var a = library ? await api.libraryAlbum(id) : await api.album(id);
          // Albums over Apple's first page of tracks: fetch the rest.
          var next = a.tracksNextOffset;
          final tracks = [...a.tracks];
          while (next != null && tracks.length < 1000) {
            final page = library ? await api.libraryAlbumTracks(id, next) : await api.albumTracks(id, next);
            tracks.addAll(page.items);
            next = page.nextOffset;
          }
          if (tracks.length != a.tracks.length) a = a.copyWithTracks(tracks, null);
          return a;
        },
      );

  Future<AppleArtist> artist(String id) => _cache.get('${api.storefront}:artist:$id', _catalogTtl, () => api.artist(id));

  Future<AppleSection> artistView(String id, String view, int offset) =>
      _cache.get('${api.storefront}:artist:$id:$view:$offset', _catalogTtl, () => api.artistView(id, view, offset: offset));

  /// Loads the playlist with its first page of tracks; use [playlistMore] for the rest.
  Future<ApplePlaylist> playlist(String id, {bool library = false}) => _cache.get(
        library ? 'me:playlist:$id' : '${api.storefront}:playlist:$id',
        library ? _personalTtl : _catalogTtl,
        () => library ? api.libraryPlaylist(id) : api.playlist(id),
      );

  Future<ApplePage<AppleTrack>> playlistMore(String id, int offset, {bool library = false}) =>
      library ? api.libraryPlaylistTracks(id, offset) : api.playlistTracks(id, offset);

  Future<AppleTrack> song(String id) => _cache.get('${api.storefront}:song:$id', _catalogTtl, () => api.song(id));

  // ───────────────────────── Library ─────────────────────────

  Future<ApplePage<AppleLibraryItem>> libraryPage(String type, int offset) =>
      _cache.get('me:lib:$type:$offset', _personalTtl, () => api.library(type, offset: offset));

  Future<List<AppleResource>> recentlyAdded() => _cache.get('me:recentlyAdded', _personalTtl, () => api.recentlyAdded());
  Future<List<AppleResource>> recentlyPlayed() => _cache.get('me:recentlyPlayed', _personalTtl, () => api.recentlyPlayed());
  Future<List<AppleTrack>> recentTracks() => _cache.get('me:recentTracks', _personalTtl, () => api.recentTracks());
  Future<List<AppleResource>> heavyRotation() => _cache.get('me:heavy', _personalTtl, () => api.heavyRotation());

  static List<AppleLibraryItem> sortLibrary(List<AppleLibraryItem> items, LibrarySort sort) {
    final out = [...items];
    switch (sort) {
      case LibrarySort.recentlyAdded:
        out.sort((a, b) => (b.dateAdded ?? DateTime(0)).compareTo(a.dateAdded ?? DateTime(0)));
      case LibrarySort.title:
        out.sort((a, b) => a.resource.title.toLowerCase().compareTo(b.resource.title.toLowerCase()));
      case LibrarySort.artist:
        out.sort((a, b) => (a.resource.subtitle ?? '').toLowerCase().compareTo((b.resource.subtitle ?? '').toLowerCase()));
    }
    return out;
  }

  static List<AppleLibraryItem> filterLibrary(List<AppleLibraryItem> items, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items
        .where((i) => i.resource.title.toLowerCase().contains(q) || (i.resource.subtitle ?? '').toLowerCase().contains(q))
        .toList();
  }

  // ───────────────────────── Writes (confirmed by Apple before returning) ─────────────────────────

  Future<void> addToLibrary(AppleResource r) async {
    switch (r) {
      case AppleTrack(:final catalogId?):
        await api.addToLibrary(songs: [catalogId]);
      case AppleAlbum(:final catalogId?):
        await api.addToLibrary(albums: [catalogId]);
      case ApplePlaylist(:final catalogId?):
        await api.addToLibrary(playlists: [catalogId]);
      default:
        throw const AppleMusicException(AppleMusicErrorKind.unsupported, 'This item can’t be added to your library.');
    }
    clearPersonal();
  }

  Future<ApplePlaylist> createPlaylist(String name, {String? description, List<AppleTrack> tracks = const []}) async {
    final p = await api.createPlaylist(name, description: description, tracks: tracks);
    clearPersonal();
    return p;
  }

  Future<void> addToPlaylist(ApplePlaylist playlist, List<AppleTrack> tracks) async {
    await api.addTracksToPlaylist(playlist.id, tracks);
    _cache.invalidate((k) => k.contains('playlist:${playlist.id}') || k.startsWith('me:lib:playlists'));
  }

  /// Library playlists the user can add songs to.
  Future<List<ApplePlaylist>> editablePlaylists() async {
    final out = <ApplePlaylist>[];
    int? offset = 0;
    while (offset != null && out.length < 500) {
      final page = await libraryPage('playlists', offset);
      out.addAll(page.items.map((i) => i.resource).whereType<ApplePlaylist>().where((p) => p.canEdit));
      offset = page.nextOffset;
    }
    return out;
  }

  // ───────────────────────── Favourites (Apple "love" ratings) ─────────────────────────

  static String? ratingType(AppleResource r) => switch (r) {
        AppleTrack(:final type) => type,
        AppleAlbum(:final type) => type,
        ApplePlaylist(:final type) => type,
        _ => null,
      };

  Future<bool> isFavourite(AppleResource r) async {
    final type = ratingType(r);
    if (type == null) return false;
    return await api.rating(type, r.id) == 1;
  }

  Future<void> setFavourite(AppleResource r, bool loved) async {
    final type = ratingType(r);
    if (type == null) throw const AppleMusicException(AppleMusicErrorKind.unsupported, 'This item can’t be favourited.');
    loved ? await api.setRating(type, r.id, 1) : await api.clearRating(type, r.id);
  }
}
