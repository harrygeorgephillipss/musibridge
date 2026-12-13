import 'package:flutter_test/flutter_test.dart';
import 'package:mochy_apple_music/mochy_apple_music.dart';

import 'support/fakes.dart';

class Session implements AppleMusicSessionContext {
  bool rejected = false;
  String? token = 'user';
  @override
  String get storefront => 'in';
  @override
  Future<String?> musicUserToken() async => token;
  @override
  void onAuthorizationRejected() => rejected = true;
}

void main() {
  late FakeTransport transport;
  late Session session;
  late AppleMusicRepository repo;

  Map<String, Object?> list(List<Map<String, Object?>> data) => {'data': data};

  setUp(() {
    session = Session();
    transport = FakeTransport({
      'me.recommendations': (_, _) => {
            'data': [
              {
                'id': 'r1',
                'attributes': {'title': {'stringForDisplay': 'Made for You'}},
                'relationships': {'contents': {'data': [album('1')]}},
              },
            ],
          },
      'me.recentTracks': (_, _) => list([song('5')]),
      'me.recentPlayed': (_, _) => list([album('2')]),
      'me.heavyRotation': (_, _) => list([album('3')]),
      'me.recentlyAdded': (_, _) => list([]),
      'me.library.list': (_, _) => list([]),
      'me.recentStations': (_, _) => const AppleMusicException(AppleMusicErrorKind.network, 'x'),
      'catalog.charts': (_, _) => {'results': {}},
      'catalog.get': (p, _) => switch (p['type']) {
            'albums' => list([album('3')]),
            'artists' => list([
                {
                  'id': '700',
                  'type': 'artists',
                  'attributes': {'name': 'Shreya Ghoshal'},
                  'views': {
                    'similar-artists': {
                      'data': [
                        {'id': '701', 'type': 'artists', 'attributes': {'name': 'Sunidhi'}},
                      ],
                    },
                  },
                },
              ]),
            _ => list([]),
          },
    });
    repo = AppleMusicRepository(AppleMusicApi(transport, session));
  });

  test('Listen Now builds shelves from real endpoints and skips failures', () async {
    final shelves = await repo.listenNow();
    expect(shelves.map((s) => s.title), ['Made for You', 'Continue Listening', 'Recently Played', 'Your Favourites', 'Similar to Shreya Ghoshal']);
    expect(shelves.first.style, ShelfStyle.hero);
    // Catalogue requests carry the storefront, personal ones the user token.
    expect(transport.calls.firstWhere((c) => c.op == 'catalog.charts').params['storefront'], 'in');
    expect(transport.calls.firstWhere((c) => c.op == 'me.recommendations').userToken, 'user');
    expect(transport.calls.firstWhere((c) => c.op == 'catalog.charts').userToken, isNull);
  });

  test('Listen Now is memoised', () async {
    await repo.listenNow();
    final n = transport.calls.length;
    await repo.listenNow();
    expect(transport.calls.length, n);
    await repo.listenNow(refresh: true);
    expect(transport.calls.length, greaterThan(n));
  });

  test('a rejected user token surfaces as reconnect and notifies the session', () async {
    transport.responses['me.recommendations'] =
        (_, _) => const AppleMusicException(AppleMusicErrorKind.authorizationRequired, 'expired');
    await expectLater(repo.listenNow(), throwsA(isA<AppleMusicException>().having((e) => e.needsReconnect, 'reconnect', isTrue)));
    expect(session.rejected, isTrue);
  });

  test('personal calls fail fast when not connected', () async {
    session.token = null;
    await expectLater(repo.api.recentTracks(), throwsA(isA<AppleMusicException>()));
    expect(transport.calls, isEmpty);
  });

  test('albums fetch remaining track pages', () async {
    transport.responses['catalog.get'] = (_, _) => list([album('9', tracks: [song('1')], next: '/v1/x?offset=1')]);
    transport.responses['catalog.relationship'] = (p, _) => {'data': [song('2')]};
    final a = await repo.album('9');
    expect(a.tracks.map((t) => t.id), ['1', '2']);
  });

  test('createPlaylist sends catalogue and library refs and returns Apple’s playlist', () async {
    transport.responses['me.playlists.create'] = (p, _) => AppleApiResponse(status: 201, body: list([
          {'id': 'p.new', 'type': 'library-playlists', 'attributes': {'name': p['name'], 'canEdit': true}},
        ]));
    final tracks = [
      AppleResource.from(song('11')) as AppleTrack,
      AppleResource.from(librarySong('i.2', catalogId: '22')) as AppleTrack,
    ];
    final p = await repo.createPlaylist('Drive', description: ' ', tracks: tracks);
    expect(p.id, 'p.new');
    expect(p.canEdit, isTrue);
    final sent = transport.calls.last.params;
    expect(sent.containsKey('description'), isFalse);
    expect(sent['tracks'], [
      {'id': '11', 'type': 'songs'},
      {'id': 'i.2', 'type': 'library-songs'},
    ]);
  });

  test('favourites use Apple love ratings', () async {
    transport.responses['me.ratings.get'] = (_, _) => {
          'data': [
            {'id': '11', 'type': 'ratings', 'attributes': {'value': 1}},
          ],
        };
    transport.responses['me.ratings.delete'] = (_, _) => const AppleApiResponse(status: 204, body: null);
    final t = AppleResource.from(song('11')) as AppleTrack;
    expect(await repo.isFavourite(t), isTrue);
    await repo.setFavourite(t, false);
    expect(transport.calls.last.op, 'me.ratings.delete');
  });

  test('library sorting and filtering', () {
    final items = AppleLibraryItem.listFrom([
      {'id': 'b', 'type': 'library-songs', 'attributes': {'name': 'beta', 'artistName': 'Z', 'dateAdded': '2024-01-01T00:00:00Z'}},
      {'id': 'a', 'type': 'library-songs', 'attributes': {'name': 'Alpha', 'artistName': 'Y', 'dateAdded': '2025-01-01T00:00:00Z'}},
    ]);
    expect(AppleMusicRepository.sortLibrary(items, LibrarySort.title).map((i) => i.resource.id), ['a', 'b']);
    expect(AppleMusicRepository.sortLibrary(items, LibrarySort.recentlyAdded).first.resource.id, 'a');
    expect(AppleMusicRepository.filterLibrary(items, 'z').single.resource.id, 'b');
  });
}
