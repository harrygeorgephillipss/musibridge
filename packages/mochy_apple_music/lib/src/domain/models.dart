import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import 'json.dart';

/// Domain models for Apple Music resources, parsed from the real Apple Music
/// API resource objects (`{id, type, attributes, relationships, views}`).
///
/// Reference: https://developer.apple.com/documentation/applemusicapi

// ───────────────────────────── Artwork ─────────────────────────────

@immutable
class AppleArtwork {
  const AppleArtwork({
    required this.urlTemplate,
    this.width,
    this.height,
    this.backgroundColor,
    this.textColor1,
    this.textColor2,
    this.textColor3,
    this.textColor4,
  });

  /// Apple's template, e.g. `https://is1-ssl.mzstatic.com/.../{w}x{h}bb.jpg`.
  final String urlTemplate;
  final int? width;
  final int? height;

  /// Colours Apple derives from the artwork; used for artwork-led backgrounds
  /// without decoding the image on device.
  final Color? backgroundColor;
  final Color? textColor1;
  final Color? textColor2;
  final Color? textColor3;
  final Color? textColor4;

  static AppleArtwork? from(Object? raw) {
    final m = asJson(raw);
    final url = readString(m, 'url');
    if (url == null) return null;
    return AppleArtwork(
      urlTemplate: url,
      width: readInt(m, 'width'),
      height: readInt(m, 'height'),
      backgroundColor: _hex(readString(m, 'bgColor')),
      textColor1: _hex(readString(m, 'textColor1')),
      textColor2: _hex(readString(m, 'textColor2')),
      textColor3: _hex(readString(m, 'textColor3')),
      textColor4: _hex(readString(m, 'textColor4')),
    );
  }

  static Color? _hex(String? s) {
    if (s == null || !RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(s)) return null;
    return Color(0xFF000000 | int.parse(s, radix: 16));
  }

  /// URL for a square-ish image of [size] logical × device pixels. Never asks
  /// for more pixels than Apple says the source has.
  String url(int size, {int? height}) {
    var w = size;
    var h = height ?? size;
    final maxW = width;
    if (maxW != null && maxW > 0 && w > maxW) {
      h = (h * maxW / w).round();
      w = maxW;
    }
    return urlTemplate
        .replaceAll('{w}', '$w')
        .replaceAll('{h}', '$h')
        .replaceAll('{c}', 'bb')
        .replaceAll('{f}', 'jpg');
  }
}

// ───────────────────────────── Resources ─────────────────────────────

/// Any Apple Music resource the module understands.
@immutable
sealed class AppleResource {
  const AppleResource({required this.id, required this.type, this.artwork});

  final String id;

  /// Apple's resource type, e.g. `songs`, `library-albums`.
  final String type;
  final AppleArtwork? artwork;

  String get title;
  String? get subtitle;

  bool get isLibrary => type.startsWith('library-');

  static AppleResource? from(Object? raw) {
    final m = asJson(raw);
    final type = readString(m, 'type');
    final id = readString(m, 'id');
    if (type == null || id == null) return null;
    switch (type) {
      case 'songs':
      case 'library-songs':
        return AppleTrack.from(m);
      case 'albums':
      case 'library-albums':
        return AppleAlbum.from(m);
      case 'artists':
      case 'library-artists':
        return AppleArtist.from(m);
      case 'playlists':
      case 'library-playlists':
        return ApplePlaylist.from(m);
      case 'stations':
        return AppleStation.from(m);
      default:
        // music-videos, curators, etc. are not surfaced by this module.
        return null;
    }
  }

  static List<AppleResource> listFrom(Object? data) =>
      [for (final e in asJsonList(data)) ?AppleResource.from(e)];
}

/// Catalogue song (`songs`) or library song (`library-songs`).
final class AppleTrack extends AppleResource {
  const AppleTrack({
    required super.id,
    required super.type,
    super.artwork,
    required this.name,
    required this.artistName,
    this.albumName,
    this.durationMs,
    this.trackNumber,
    this.discNumber,
    this.isExplicit = false,
    this.genreNames = const [],
    this.releaseDate,
    this.composerName,
    this.isrc,
    this.hasLyrics = false,
    this.audioVariants = const [],
    this.catalogId,
    this.albumId,
    this.artistIds = const [],
    this.url,
  });

  final String name;
  final String artistName;
  final String? albumName;
  final int? durationMs;
  final int? trackNumber;
  final int? discNumber;
  final bool isExplicit;
  final List<String> genreNames;
  final DateTime? releaseDate;
  final String? composerName;
  final String? isrc;
  final bool hasLyrics;

  /// Apple catalogue metadata (`extend=audioVariants`): formats Apple has the
  /// song in, e.g. `lossless`, `hi-res-lossless`, `dolby-atmos`. This describes
  /// the catalogue item, not what the Android SDK streams.
  final List<String> audioVariants;

  /// Catalogue id used by MusicKit playback. Null for uploaded library songs,
  /// which the Android SDK's catalogue queue cannot play.
  final String? catalogId;
  final String? albumId;
  final List<String> artistIds;
  final String? url;

  @override
  String get title => name;
  @override
  String? get subtitle => artistName;

  bool get isPlayable => catalogId != null;
  Duration? get duration => durationMs == null ? null : Duration(milliseconds: durationMs!);

  static AppleTrack from(Json m) {
    final a = asJson(m['attributes']);
    final rel = asJson(m['relationships']);
    final type = readString(m, 'type') ?? 'songs';
    final id = readString(m, 'id')!;
    final play = PlayParams.from(a);
    String? catalogId;
    if (type == 'songs') {
      catalogId = id;
    } else {
      catalogId = play?.catalogId ?? _firstId(asJson(rel['catalog'])['data']);
    }
    return AppleTrack(
      id: id,
      type: type,
      artwork: AppleArtwork.from(a['artwork']),
      name: readString(a, 'name') ?? 'Unknown song',
      artistName: readString(a, 'artistName') ?? '',
      albumName: readString(a, 'albumName'),
      durationMs: readInt(a, 'durationInMillis'),
      trackNumber: readInt(a, 'trackNumber'),
      discNumber: readInt(a, 'discNumber'),
      isExplicit: readString(a, 'contentRating') == 'explicit',
      genreNames: readStrings(a, 'genreNames'),
      releaseDate: readDate(a, 'releaseDate'),
      composerName: readString(a, 'composerName'),
      isrc: readString(a, 'isrc'),
      hasLyrics: readBool(a, 'hasLyrics'),
      audioVariants: readStrings(a, 'audioVariants'),
      catalogId: catalogId,
      albumId: _firstId(asJson(rel['albums'])['data']),
      artistIds: [for (final r in asJsonList(asJson(rel['artists'])['data'])) ?readString(r, 'id')],
      url: readString(a, 'url'),
    );
  }
}

String? _firstId(Object? data) {
  final list = asJsonList(data);
  return list.isEmpty ? null : readString(list.first, 'id');
}

/// A named, pageable list Apple returns as a view (`views.top-songs`) or relationship.
@immutable
class AppleSection {
  const AppleSection({required this.key, required this.title, required this.items, this.nextOffset});

  final String key;
  final String? title;
  final List<AppleResource> items;
  final int? nextOffset;

  bool get isEmpty => items.isEmpty;

  static AppleSection from(String key, Object? raw) {
    final m = asJson(raw);
    return AppleSection(
      key: key,
      title: readString(asJson(m['attributes']), 'title'),
      items: AppleResource.listFrom(m['data']),
      nextOffset: _offset(m['next']),
    );
  }
}

int? _offset(Object? next) {
  if (next is! String) return null;
  final match = RegExp(r'[?&]offset=(\d+)').firstMatch(next);
  return match == null ? null : int.parse(match.group(1)!);
}

Map<String, AppleSection> _views(Json m) {
  final v = asJson(m['views']);
  return {for (final e in v.entries) e.key: AppleSection.from(e.key, e.value)};
}

final class AppleAlbum extends AppleResource {
  const AppleAlbum({
    required super.id,
    required super.type,
    super.artwork,
    required this.name,
    required this.artistName,
    this.releaseDate,
    this.genreNames = const [],
    this.trackCount,
    this.isSingle = false,
    this.isCompilation = false,
    this.isExplicit = false,
    this.notes,
    this.shortNotes,
    this.recordLabel,
    this.copyright,
    this.audioVariants = const [],
    this.tracks = const [],
    this.tracksNextOffset,
    this.artistIds = const [],
    this.catalogId,
    this.views = const {},
  });

  final String name;
  final String artistName;
  final DateTime? releaseDate;
  final List<String> genreNames;
  final int? trackCount;
  final bool isSingle;
  final bool isCompilation;
  final bool isExplicit;
  final String? notes;
  final String? shortNotes;
  final String? recordLabel;
  final String? copyright;
  final List<String> audioVariants;
  final List<AppleTrack> tracks;
  final int? tracksNextOffset;
  final List<String> artistIds;
  final String? catalogId;
  final Map<String, AppleSection> views;

  @override
  String get title => name;
  @override
  String? get subtitle => artistName;

  Duration get totalDuration =>
      tracks.fold(Duration.zero, (sum, t) => sum + (t.duration ?? Duration.zero));

  static AppleAlbum from(Json m) {
    final a = asJson(m['attributes']);
    final rel = asJson(m['relationships']);
    final tracksRel = asJson(rel['tracks']);
    final type = readString(m, 'type') ?? 'albums';
    final id = readString(m, 'id')!;
    return AppleAlbum(
      id: id,
      type: type,
      artwork: AppleArtwork.from(a['artwork']),
      name: readString(a, 'name') ?? 'Unknown album',
      artistName: readString(a, 'artistName') ?? '',
      releaseDate: readDate(a, 'releaseDate'),
      genreNames: readStrings(a, 'genreNames'),
      trackCount: readInt(a, 'trackCount'),
      isSingle: readBool(a, 'isSingle'),
      isCompilation: readBool(a, 'isCompilation'),
      isExplicit: readString(a, 'contentRating') == 'explicit',
      notes: editorialNotes(a),
      shortNotes: editorialNotes(a, preferShort: true),
      recordLabel: readString(a, 'recordLabel'),
      copyright: readString(a, 'copyright'),
      audioVariants: readStrings(a, 'audioVariants'),
      tracks: [for (final r in AppleResource.listFrom(tracksRel['data'])) if (r is AppleTrack) r],
      tracksNextOffset: _offset(tracksRel['next']),
      artistIds: [for (final r in asJsonList(asJson(rel['artists'])['data'])) ?readString(r, 'id')],
      catalogId: type == 'albums' ? id : (PlayParams.from(a)?.catalogId ?? _firstId(asJson(rel['catalog'])['data'])),
      views: _views(m),
    );
  }

  AppleAlbum copyWithTracks(List<AppleTrack> tracks, int? nextOffset) => AppleAlbum(
        id: id,
        type: type,
        artwork: artwork,
        name: name,
        artistName: artistName,
        releaseDate: releaseDate,
        genreNames: genreNames,
        trackCount: trackCount,
        isSingle: isSingle,
        isCompilation: isCompilation,
        isExplicit: isExplicit,
        notes: notes,
        shortNotes: shortNotes,
        recordLabel: recordLabel,
        copyright: copyright,
        audioVariants: audioVariants,
        tracks: tracks,
        tracksNextOffset: nextOffset,
        artistIds: artistIds,
        catalogId: catalogId,
        views: views,
      );
}

final class AppleArtist extends AppleResource {
  const AppleArtist({
    required super.id,
    required super.type,
    super.artwork,
    required this.name,
    this.genreNames = const [],
    this.notes,
    this.views = const {},
    this.catalogId,
  });

  final String name;
  final List<String> genreNames;

  /// Apple's editorial notes; the closest thing to a biography the API offers.
  final String? notes;
  final Map<String, AppleSection> views;
  final String? catalogId;

  @override
  String get title => name;
  @override
  String? get subtitle => genreNames.isEmpty ? null : genreNames.first;

  AppleSection? view(String key) => views[key];

  static AppleArtist from(Json m) {
    final a = asJson(m['attributes']);
    final rel = asJson(m['relationships']);
    final type = readString(m, 'type') ?? 'artists';
    final id = readString(m, 'id')!;
    final catalog = asJsonList(asJson(rel['catalog'])['data']);
    // Library artists carry no artwork; borrow the catalogue artist's when included.
    final artwork = AppleArtwork.from(a['artwork']) ??
        (catalog.isEmpty ? null : AppleArtwork.from(asJson(catalog.first['attributes'])['artwork']));
    return AppleArtist(
      id: id,
      type: type,
      artwork: artwork,
      name: readString(a, 'name') ?? 'Unknown artist',
      genreNames: readStrings(a, 'genreNames'),
      notes: editorialNotes(a),
      views: _views(m),
      catalogId: type == 'artists' ? id : (catalog.isEmpty ? null : readString(catalog.first, 'id')),
    );
  }
}

final class ApplePlaylist extends AppleResource {
  const ApplePlaylist({
    required super.id,
    required super.type,
    super.artwork,
    required this.name,
    this.curatorName,
    this.description,
    this.shortDescription,
    this.playlistType,
    this.lastModified,
    this.canEdit = false,
    this.tracks = const [],
    this.tracksNextOffset,
    this.catalogId,
  });

  final String name;
  final String? curatorName;
  final String? description;
  final String? shortDescription;

  /// `editorial`, `external`, `personal-mix`, `replay`, `user-shared`.
  final String? playlistType;
  final DateTime? lastModified;

  /// Library playlists only: Apple reports whether the user may add tracks.
  final bool canEdit;
  final List<AppleTrack> tracks;
  final int? tracksNextOffset;
  final String? catalogId;

  @override
  String get title => name;
  @override
  String? get subtitle => curatorName ?? (isLibrary ? 'Your playlist' : null);

  bool get isEditorial => playlistType == 'editorial' || playlistType == 'personal-mix' || playlistType == 'replay';

  Duration get totalDuration => tracks.fold(Duration.zero, (sum, t) => sum + (t.duration ?? Duration.zero));

  static ApplePlaylist from(Json m) {
    final a = asJson(m['attributes']);
    final rel = asJson(m['relationships']);
    final tracksRel = asJson(rel['tracks']);
    final type = readString(m, 'type') ?? 'playlists';
    final id = readString(m, 'id')!;
    final desc = asJson(a['description']);
    return ApplePlaylist(
      id: id,
      type: type,
      artwork: AppleArtwork.from(a['artwork']),
      name: readString(a, 'name') ?? 'Untitled playlist',
      curatorName: readString(a, 'curatorName'),
      description: stripHtml(readString(desc, 'standard')) ?? stripHtml(readString(desc, 'short')) ?? editorialNotes(a),
      shortDescription: stripHtml(readString(desc, 'short')) ?? editorialNotes(a, preferShort: true),
      playlistType: readString(a, 'playlistType'),
      lastModified: readDate(a, 'lastModifiedDate') ?? readDate(a, 'dateAdded'),
      canEdit: readBool(a, 'canEdit'),
      tracks: [for (final r in AppleResource.listFrom(tracksRel['data'])) if (r is AppleTrack) r],
      tracksNextOffset: _offset(tracksRel['next']),
      catalogId: type == 'playlists' ? id : PlayParams.from(a)?.catalogId,
    );
  }

  ApplePlaylist copyWithTracks(List<AppleTrack> tracks, int? nextOffset) => ApplePlaylist(
        id: id,
        type: type,
        artwork: artwork,
        name: name,
        curatorName: curatorName,
        description: description,
        shortDescription: shortDescription,
        playlistType: playlistType,
        lastModified: lastModified,
        canEdit: canEdit,
        tracks: tracks,
        tracksNextOffset: nextOffset,
        catalogId: catalogId,
      );
}

final class AppleStation extends AppleResource {
  const AppleStation({
    required super.id,
    required super.type,
    super.artwork,
    required this.name,
    this.isLive = false,
    this.notes,
  });

  final String name;
  final bool isLive;
  final String? notes;

  @override
  String get title => name;
  @override
  String? get subtitle => isLive ? 'Live' : notes;

  static AppleStation from(Json m) {
    final a = asJson(m['attributes']);
    return AppleStation(
      id: readString(m, 'id')!,
      type: 'stations',
      artwork: AppleArtwork.from(a['artwork']),
      name: readString(a, 'name') ?? 'Station',
      isLive: readBool(a, 'isLive'),
      notes: editorialNotes(a, preferShort: true),
    );
  }
}

@immutable
class AppleGenre {
  const AppleGenre({required this.id, required this.name, this.parentId});

  final String id;
  final String name;
  final String? parentId;

  static List<AppleGenre> listFrom(Object? data) => [
        for (final g in asJsonList(data))
          if (readString(g, 'id') != null)
            AppleGenre(
              id: readString(g, 'id')!,
              name: readString(asJson(g['attributes']), 'name') ?? 'Genre',
              parentId: readString(asJson(g['attributes']), 'parentId'),
            ),
      ];
}

/// Apple "activities" (moods / moments such as Chill or Workout) with their playlists.
@immutable
class AppleActivity {
  const AppleActivity({required this.id, required this.name, this.artwork, this.playlists = const []});

  final String id;
  final String name;
  final AppleArtwork? artwork;
  final List<ApplePlaylist> playlists;

  static List<AppleActivity> listFrom(Object? data) => [
        for (final m in asJsonList(data))
          if (readString(m, 'id') != null)
            AppleActivity(
              id: readString(m, 'id')!,
              name: readString(asJson(m['attributes']), 'name') ?? 'Mood',
              artwork: AppleArtwork.from(asJson(m['attributes'])['artwork']),
              playlists: [
                for (final r in AppleResource.listFrom(asJson(asJson(m['relationships'])['playlists'])['data']))
                  if (r is ApplePlaylist) r,
              ],
            ),
      ];
}

/// An item from the user's library, with when it was added.
@immutable
class AppleLibraryItem {
  const AppleLibraryItem({required this.resource, this.dateAdded});

  final AppleResource resource;
  final DateTime? dateAdded;

  static List<AppleLibraryItem> listFrom(Object? data) => [
        for (final m in asJsonList(data))
          if (AppleResource.from(m) case final r?)
            AppleLibraryItem(resource: r, dateAdded: readDate(asJson(m['attributes']), 'dateAdded')),
      ];
}

/// A page of results with Apple's continuation offset.
@immutable
class ApplePage<T> {
  const ApplePage(this.items, this.nextOffset);

  final List<T> items;
  final int? nextOffset;

  bool get hasMore => nextOffset != null;
}

@immutable
class AppleSearchResult {
  const AppleSearchResult({
    this.topResults = const [],
    this.songs = const ApplePage([], null),
    this.albums = const ApplePage([], null),
    this.artists = const ApplePage([], null),
    this.playlists = const ApplePage([], null),
    this.stations = const ApplePage([], null),
  });

  final List<AppleResource> topResults;
  final ApplePage<AppleTrack> songs;
  final ApplePage<AppleAlbum> albums;
  final ApplePage<AppleArtist> artists;
  final ApplePage<ApplePlaylist> playlists;
  final ApplePage<AppleStation> stations;

  bool get isEmpty =>
      topResults.isEmpty &&
      songs.items.isEmpty &&
      albums.items.isEmpty &&
      artists.items.isEmpty &&
      playlists.items.isEmpty &&
      stations.items.isEmpty;

  static AppleSearchResult from(Object? body) {
    final results = asJson(asJson(body)['results']);
    ApplePage<T> page<T extends AppleResource>(String key) {
      final group = asJson(results[key]);
      return ApplePage([for (final r in AppleResource.listFrom(group['data'])) if (r is T) r], _offset(group['next']));
    }

    return AppleSearchResult(
      topResults: AppleResource.listFrom(asJson(results['top'])['data']),
      songs: page<AppleTrack>('songs'),
      albums: page<AppleAlbum>('albums'),
      artists: page<AppleArtist>('artists'),
      playlists: page<ApplePlaylist>('playlists'),
      stations: page<AppleStation>('stations'),
    );
  }

  /// Library search uses `library-songs`, `library-albums`… keys.
  static AppleSearchResult fromLibrary(Object? body) {
    final results = asJson(asJson(body)['results']);
    ApplePage<T> page<T extends AppleResource>(String key) {
      final group = asJson(results[key]);
      return ApplePage([for (final r in AppleResource.listFrom(group['data'])) if (r is T) r], _offset(group['next']));
    }

    return AppleSearchResult(
      songs: page<AppleTrack>('library-songs'),
      albums: page<AppleAlbum>('library-albums'),
      artists: page<AppleArtist>('library-artists'),
      playlists: page<ApplePlaylist>('library-playlists'),
    );
  }
}

/// Search suggestions (`/search/suggestions`).
@immutable
class AppleSearchSuggestions {
  const AppleSearchSuggestions({this.terms = const [], this.topResults = const []});

  final List<String> terms;
  final List<AppleResource> topResults;

  static AppleSearchSuggestions from(Object? body) {
    final suggestions = asJsonList(asJson(asJson(body)['results'])['suggestions']);
    final terms = <String>[];
    final top = <AppleResource>[];
    for (final s in suggestions) {
      final kind = readString(s, 'kind');
      if (kind == 'terms') {
        final t = readString(s, 'displayTerm') ?? readString(s, 'searchTerm');
        if (t != null) terms.add(t);
      } else if (kind == 'topResults') {
        final r = AppleResource.from(s['content']);
        if (r != null) top.add(r);
      }
    }
    return AppleSearchSuggestions(terms: terms, topResults: top);
  }
}

/// One chart (e.g. "Top Songs") from `/charts`.
@immutable
class AppleChart {
  const AppleChart({required this.name, required this.chart, required this.kind, required this.items, this.nextOffset});

  final String name;
  final String chart;

  /// `songs`, `albums` or `playlists`.
  final String kind;
  final List<AppleResource> items;
  final int? nextOffset;

  /// Parses `results.songs[]`, `results.albums[]`, `results.playlists[]`, and
  /// the optional `cityCharts` / `dailyGlobalTopCharts` playlists.
  static List<AppleChart> listFrom(Object? body) {
    final results = asJson(asJson(body)['results']);
    final out = <AppleChart>[];
    for (final kind in const ['songs', 'albums', 'playlists', 'cityCharts', 'dailyGlobalTopCharts']) {
      for (final c in asJsonList(results[kind])) {
        out.add(AppleChart(
          name: readString(c, 'name') ?? kind,
          chart: readString(c, 'chart') ?? kind,
          kind: kind,
          items: AppleResource.listFrom(c['data']),
          nextOffset: _offset(c['next']),
        ));
      }
    }
    return out;
  }
}

/// A personal recommendation shelf from `/v1/me/recommendations` ("Made for You", …).
@immutable
class AppleRecommendation {
  const AppleRecommendation({required this.id, required this.title, required this.items, this.reason});

  final String id;
  final String title;
  final String? reason;
  final List<AppleResource> items;

  static List<AppleRecommendation> listFrom(Object? body) => [
        for (final m in asJsonList(asJson(body)['data']))
          if (readString(m, 'id') != null)
            AppleRecommendation(
              id: readString(m, 'id')!,
              title: readString(asJson(asJson(m['attributes'])['title']), 'stringForDisplay') ?? 'For You',
              reason: readString(asJson(asJson(m['attributes'])['reason']), 'stringForDisplay'),
              items: AppleResource.listFrom(asJson(asJson(m['relationships'])['contents'])['data']),
            ),
      ];
}

/// What Mochy knows about the user's Apple Music access.
enum AppleSubscriptionState {
  /// Not yet determined (not connected, or not checked).
  unknown,

  /// Authorized and Apple accepted the token for personal requests.
  active,

  /// Apple's auth flow reported the account has no Apple Music subscription.
  noSubscription,

  /// Apple's auth flow reported the subscription has lapsed.
  expired,
}
