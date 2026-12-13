import '../domain/json.dart';
import '../domain/models.dart';
import 'errors.dart';
import 'transport.dart';

/// Supplies the per-user context every request needs.
abstract interface class AppleMusicSessionContext {
  /// Two-letter storefront, from `/v1/me/storefront` once connected, otherwise
  /// the device region.
  String get storefront;

  /// Music User Token, or null when Apple Music is not connected.
  Future<String?> musicUserToken();

  /// Called when Apple rejects the Music User Token (expired or revoked).
  void onAuthorizationRejected();
}

/// Typed access to every Apple Music API operation the module uses.
class AppleMusicApi {
  AppleMusicApi(this._transport, this._session);

  final AppleMusicTransport _transport;
  final AppleMusicSessionContext _session;

  static const _songExtend = ['audioVariants'];

  /// Storefront every catalogue request is made against.
  String get storefront => _session.storefront;

  Future<AppleApiResponse> _catalog(String op, Map<String, Object?> params) =>
      _transport.call(op, {'storefront': _session.storefront, ...params});

  Future<AppleApiResponse> _me(String op, [Map<String, Object?> params = const {}]) async {
    final token = await _session.musicUserToken();
    if (token == null) {
      throw const AppleMusicException(AppleMusicErrorKind.authorizationRequired, 'Connect Apple Music to see your music.');
    }
    try {
      return await _transport.call(op, params, musicUserToken: token);
    } on AppleMusicException catch (e) {
      if (e.kind == AppleMusicErrorKind.authorizationRequired) _session.onAuthorizationRejected();
      rethrow;
    }
  }

  // ───────────────────────── Catalogue ─────────────────────────

  Future<AppleSearchResult> search(
    String term, {
    List<String> types = const ['songs', 'albums', 'artists', 'playlists'],
    int limit = 25,
    int offset = 0,
    bool topResults = true,
  }) async {
    final r = await _catalog('catalog.search', {
      'term': term,
      'types': types,
      'limit': limit,
      'offset': offset,
      'topResults': topResults,
    });
    return AppleSearchResult.from(r.body);
  }

  Future<AppleSearchSuggestions> searchSuggestions(String term) async {
    final r = await _catalog('catalog.searchSuggestions', {
      'term': term,
      'kinds': ['terms', 'topResults'],
    });
    return AppleSearchSuggestions.from(r.body);
  }

  Future<List<AppleChart>> charts({
    List<String> types = const ['songs', 'albums', 'playlists'],
    String? genreId,
    int limit = 25,
    int offset = 0,
    bool includeRegional = false,
  }) async {
    final r = await _catalog('catalog.charts', {
      'types': types,
      'genre': ?genreId,
      'limit': limit,
      'offset': offset,
      if (includeRegional) 'with': ['cityCharts', 'dailyGlobalTopCharts'],
    });
    return AppleChart.listFrom(r.body);
  }

  Future<List<AppleGenre>> genres() async =>
      AppleGenre.listFrom(asJson((await _catalog('catalog.genres', {})).body)['data']);

  Future<List<AppleActivity>> activities() async =>
      AppleActivity.listFrom(asJson((await _catalog('catalog.activities', {'include': ['playlists']})).body)['data']);

  Future<List<AppleStation>> liveRadio() async => [
        for (final r in AppleResource.listFrom(asJson((await _catalog('catalog.liveRadio', {})).body)['data']))
          if (r is AppleStation) r,
      ];

  Future<AppleAlbum> album(String id) async {
    final r = await _catalog('catalog.get', {
      'type': 'albums',
      'id': id,
      'include': ['tracks', 'artists'],
      'extend': _songExtend,
      'views': ['other-versions', 'related-albums', 'appears-on'],
    });
    return _single(r.body, AppleAlbum.from);
  }

  Future<ApplePage<AppleTrack>> albumTracks(String id, int offset) =>
      _tracksPage(_catalog('catalog.relationship', {'type': 'albums', 'id': id, 'relationship': 'tracks', 'offset': offset}));

  static const artistViews = [
    'top-songs',
    'latest-release',
    'full-albums',
    'singles',
    'appears-on-albums',
    'similar-artists',
    'featured-playlists',
  ];

  Future<AppleArtist> artist(String id) async {
    final r = await _catalog('catalog.get', {'type': 'artists', 'id': id, 'views': artistViews});
    return _single(r.body, AppleArtist.from);
  }

  Future<AppleSection> artistView(String id, String view, {int offset = 0}) async {
    final r = await _catalog('catalog.view', {'type': 'artists', 'id': id, 'view': view, 'offset': offset});
    return AppleSection(key: view, title: null, items: AppleResource.listFrom(asJson(r.body)['data']), nextOffset: r.nextOffset);
  }

  Future<ApplePlaylist> playlist(String id) async {
    final r = await _catalog('catalog.get', {'type': 'playlists', 'id': id, 'include': ['tracks'], 'extend': _songExtend});
    return _single(r.body, ApplePlaylist.from);
  }

  Future<ApplePage<AppleTrack>> playlistTracks(String id, int offset) => _tracksPage(
      _catalog('catalog.relationship', {'type': 'playlists', 'id': id, 'relationship': 'tracks', 'offset': offset}));

  Future<AppleTrack> song(String id) async {
    final r = await _catalog('catalog.get', {'type': 'songs', 'id': id, 'include': ['albums', 'artists'], 'extend': _songExtend});
    return _single(r.body, AppleTrack.from);
  }

  Future<AppleStation> station(String id) async {
    final r = await _catalog('catalog.get', {'type': 'stations', 'id': id});
    return _single(r.body, AppleStation.from);
  }

  // ───────────────────────── Personal ─────────────────────────

  Future<String?> userStorefront() async {
    final r = await _me('me.storefront');
    final data = asJsonList(asJson(r.body)['data']);
    return data.isEmpty ? null : readString(data.first, 'id');
  }

  Future<List<AppleRecommendation>> recommendations() async =>
      AppleRecommendation.listFrom((await _me('me.recommendations', {'limit': 30})).body);

  Future<List<AppleResource>> recentlyPlayed() async =>
      AppleResource.listFrom(asJson((await _me('me.recentPlayed', {'limit': 10})).body)['data']);

  Future<List<AppleTrack>> recentTracks() async => [
        for (final r in AppleResource.listFrom(asJson((await _me('me.recentTracks', {'limit': 30})).body)['data']))
          if (r is AppleTrack) r,
      ];

  Future<List<AppleResource>> heavyRotation() async =>
      AppleResource.listFrom(asJson((await _me('me.heavyRotation', {'limit': 10})).body)['data']);

  Future<List<AppleResource>> recentlyAdded({int offset = 0}) async =>
      AppleResource.listFrom(asJson((await _me('me.recentlyAdded', {'limit': 25, 'offset': offset})).body)['data']);

  Future<List<AppleStation>> recentStations() async => [
        for (final r in AppleResource.listFrom(asJson((await _me('me.recentStations', {'limit': 10})).body)['data']))
          if (r is AppleStation) r,
      ];

  /// `type`: songs, albums, artists or playlists.
  Future<ApplePage<AppleLibraryItem>> library(String type, {int offset = 0, int limit = 100}) async {
    final r = await _me('me.library.list', {
      'type': type,
      'offset': offset,
      'limit': limit,
      if (type == 'artists') 'include': ['catalog'],
    });
    return ApplePage(AppleLibraryItem.listFrom(asJson(r.body)['data']), r.nextOffset);
  }

  Future<AppleAlbum> libraryAlbum(String id) async {
    final r = await _me('me.library.get', {'type': 'albums', 'id': id, 'include': ['tracks', 'catalog']});
    return _single(r.body, AppleAlbum.from);
  }

  Future<ApplePlaylist> libraryPlaylist(String id) async {
    final r = await _me('me.library.get', {'type': 'playlists', 'id': id, 'include': ['tracks', 'catalog']});
    return _single(r.body, ApplePlaylist.from);
  }

  Future<ApplePage<AppleTrack>> libraryPlaylistTracks(String id, int offset) =>
      _tracksPage(_me('me.library.relationship', {'type': 'playlists', 'id': id, 'relationship': 'tracks', 'offset': offset}));

  Future<ApplePage<AppleTrack>> libraryAlbumTracks(String id, int offset) =>
      _tracksPage(_me('me.library.relationship', {'type': 'albums', 'id': id, 'relationship': 'tracks', 'offset': offset}));

  Future<ApplePage<AppleResource>> libraryArtistAlbums(String id, {int offset = 0}) async {
    final r = await _me('me.library.relationship', {'type': 'artists', 'id': id, 'relationship': 'albums', 'offset': offset});
    return ApplePage(AppleResource.listFrom(asJson(r.body)['data']), r.nextOffset);
  }

  Future<AppleSearchResult> searchLibrary(String term) async =>
      AppleSearchResult.fromLibrary((await _me('me.library.search', {'term': term, 'limit': 25})).body);

  /// Adds catalogue items to the library. Apple answers 202 Accepted; the call
  /// only returns once Apple has accepted the request.
  Future<void> addToLibrary({List<String> songs = const [], List<String> albums = const [], List<String> playlists = const []}) async {
    await _me('me.library.add', {
      if (songs.isNotEmpty) 'songs': songs,
      if (albums.isNotEmpty) 'albums': albums,
      if (playlists.isNotEmpty) 'playlists': playlists,
    });
  }

  /// Creates a library playlist and returns it as Apple created it.
  Future<ApplePlaylist> createPlaylist(String name, {String? description, List<AppleTrack> tracks = const []}) async {
    final r = await _me('me.playlists.create', {
      'name': name,
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
      if (tracks.isNotEmpty) 'tracks': _trackRefs(tracks),
    });
    return _single(r.body, ApplePlaylist.from);
  }

  Future<void> addTracksToPlaylist(String playlistId, List<AppleTrack> tracks) async {
    await _me('me.playlists.addTracks', {'playlistId': playlistId, 'tracks': _trackRefs(tracks)});
  }

  /// Love (`1`), dislike (`-1`) or null if unrated.
  Future<int?> rating(String type, String id) async {
    final r = await _me('me.ratings.get', {'type': type, 'ids': [id]});
    final data = asJsonList(asJson(r.body)['data']);
    return data.isEmpty ? null : readInt(asJson(data.first['attributes']), 'value');
  }

  Future<void> setRating(String type, String id, int value) => _me('me.ratings.set', {'type': type, 'id': id, 'value': value});

  Future<void> clearRating(String type, String id) => _me('me.ratings.delete', {'type': type, 'id': id});

  // ───────────────────────── helpers ─────────────────────────

  List<Map<String, String>> _trackRefs(List<AppleTrack> tracks) => [
        for (final t in tracks)
          if (t.type == 'library-songs')
            {'id': t.id, 'type': 'library-songs'}
          else if (t.catalogId != null)
            {'id': t.catalogId!, 'type': 'songs'},
      ];

  Future<ApplePage<AppleTrack>> _tracksPage(Future<AppleApiResponse> f) async {
    final r = await f;
    return ApplePage([for (final x in AppleResource.listFrom(asJson(r.body)['data'])) if (x is AppleTrack) x], r.nextOffset);
  }

  T _single<T>(Object? body, T Function(Json) parse) {
    final data = asJsonList(asJson(body)['data']);
    if (data.isEmpty) throw const AppleMusicException(AppleMusicErrorKind.notFound, 'This item isn’t available.');
    return parse(data.first);
  }
}
