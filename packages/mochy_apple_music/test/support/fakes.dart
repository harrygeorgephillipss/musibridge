import 'package:mochy_apple_music/mochy_apple_music.dart';

/// Records calls and answers from a table, standing in for the callable proxy.
/// Bodies mirror the documented Apple Music API response shapes.
class FakeTransport implements AppleMusicTransport {
  FakeTransport(this.responses);

  final Map<String, Object? Function(Map<String, Object?> params, String? userToken)> responses;
  final calls = <({String op, Map<String, Object?> params, String? userToken})>[];
  int devTokenCalls = 0;
  DateTime devTokenExpiry = DateTime.now().toUtc().add(const Duration(days: 30));

  @override
  Future<AppleApiResponse> call(String op, Map<String, Object?> params, {String? musicUserToken}) async {
    calls.add((op: op, params: params, userToken: musicUserToken));
    final handler = responses[op];
    if (handler == null) throw StateError('Unexpected op $op');
    final result = handler(params, musicUserToken);
    if (result is AppleMusicException) throw result;
    if (result is AppleApiResponse) return result;
    return AppleApiResponse(status: 200, body: result);
  }

  @override
  Future<DeveloperTokenResponse> developerToken() async {
    devTokenCalls++;
    return DeveloperTokenResponse('dev-token-$devTokenCalls', devTokenExpiry);
  }
}

class MemoryTokenStore implements MusicUserTokenStore {
  MemoryTokenStore([this.value]);
  String? value;

  @override
  Future<void> delete() async => value = null;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String token) async => value = token;
}

Map<String, Object?> artwork([String bg = '1a2b3c']) => {
      'url': 'https://is1-ssl.mzstatic.com/image/thumb/Music/{w}x{h}bb.jpg',
      'width': 3000,
      'height': 3000,
      'bgColor': bg,
      'textColor1': 'ffffff',
      'textColor2': 'eeeeee',
    };

Map<String, Object?> song(String id, {String name = 'Song', String artist = 'Artist', bool explicit = false, int ms = 200000}) => {
      'id': id,
      'type': 'songs',
      'attributes': {
        'name': name,
        'artistName': artist,
        'albumName': 'Album',
        'durationInMillis': ms,
        'trackNumber': 1,
        'discNumber': 1,
        'genreNames': ['Bollywood', 'Music'],
        'releaseDate': '2024-03-01',
        'contentRating': explicit ? 'explicit' : null,
        'artwork': artwork(),
        'playParams': {'id': id, 'kind': 'song'},
        'audioVariants': ['lossless', 'hi-res-lossless'],
        'hasLyrics': true,
      },
      'relationships': {
        'albums': {'data': [{'id': '900', 'type': 'albums'}]},
        'artists': {'data': [{'id': '700', 'type': 'artists'}]},
      },
    };

Map<String, Object?> librarySong(String id, {String? catalogId}) => {
      'id': id,
      'type': 'library-songs',
      'attributes': {
        'name': 'Library $id',
        'artistName': 'Me',
        'durationInMillis': 1000,
        'playParams': {'id': id, 'kind': 'song', 'isLibrary': true, 'catalogId': ?catalogId},
        'dateAdded': '2025-01-02T10:00:00Z',
      },
    };

Map<String, Object?> album(String id, {List<Map<String, Object?>> tracks = const [], String? next}) => {
      'id': id,
      'type': 'albums',
      'attributes': {
        'name': 'Album $id',
        'artistName': 'Artist',
        'releaseDate': '2023',
        'genreNames': ['Malayalam'],
        'trackCount': tracks.length,
        'editorialNotes': {'standard': '<p>Line one</p><p>Line &amp; two</p>', 'short': 'Short'},
        'recordLabel': 'Label',
        'copyright': '℗ 2023',
        'artwork': artwork(),
      },
      'relationships': {
        'tracks': {'data': tracks, 'next': ?next},
        'artists': {'data': [{'id': '700', 'type': 'artists'}]},
      },
    };
