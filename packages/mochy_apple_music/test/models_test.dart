import 'package:flutter_test/flutter_test.dart';
import 'package:mochy_apple_music/mochy_apple_music.dart';

import 'support/fakes.dart';

void main() {
  group('AppleArtwork', () {
    test('fills the size template and never exceeds the source size', () {
      final a = AppleArtwork.from(artwork())!;
      expect(a.url(600), 'https://is1-ssl.mzstatic.com/image/thumb/Music/600x600bb.jpg');
      expect(a.url(5000), contains('3000x3000'));
      expect(a.backgroundColor!.toARGB32(), 0xFF1A2B3C);
    });

    test('ignores missing or malformed artwork', () {
      expect(AppleArtwork.from(null), isNull);
      expect(AppleArtwork.from({'url': 'x', 'bgColor': 'zzz'})!.backgroundColor, isNull);
    });
  });

  group('AppleTrack', () {
    test('parses catalogue songs', () {
      final t = AppleResource.from(song('123', name: 'Kesariya', explicit: true)) as AppleTrack;
      expect(t.title, 'Kesariya');
      expect(t.catalogId, '123');
      expect(t.isPlayable, isTrue);
      expect(t.isExplicit, isTrue);
      expect(t.duration, const Duration(milliseconds: 200000));
      expect(t.albumId, '900');
      expect(t.artistIds, ['700']);
      expect(t.audioVariants, ['lossless', 'hi-res-lossless']);
      expect(t.releaseDate, DateTime(2024, 3, 1));
    });

    test('library songs play via their catalogue id; uploads are not playable', () {
      final linked = AppleResource.from(librarySong('i.abc', catalogId: '555')) as AppleTrack;
      expect(linked.isLibrary, isTrue);
      expect(linked.catalogId, '555');
      final uploaded = AppleResource.from(librarySong('i.upload')) as AppleTrack;
      expect(uploaded.isPlayable, isFalse);
    });
  });

  test('AppleAlbum parses tracks, notes and continuation', () {
    final a = AppleResource.from(album('900', tracks: [song('1'), song('2')], next: '/v1/catalog/in/albums/900/tracks?offset=300'))
        as AppleAlbum;
    expect(a.tracks.map((t) => t.id), ['1', '2']);
    expect(a.tracksNextOffset, 300);
    expect(a.notes, 'Line one\n\nLine & two');
    expect(a.shortNotes, 'Short');
    expect(a.releaseDate, DateTime(2023));
    expect(a.totalDuration, const Duration(milliseconds: 400000));
  });

  test('AppleArtist parses views', () {
    final a = AppleResource.from({
      'id': '700',
      'type': 'artists',
      'attributes': {'name': 'A. R. Rahman', 'genreNames': ['Soundtrack'], 'artwork': artwork()},
      'views': {
        'top-songs': {'attributes': {'title': 'Top Songs'}, 'data': [song('1')], 'next': '/v1/x?offset=10'},
        'similar-artists': {'attributes': {'title': 'Similar Artists'}, 'data': []},
      },
    }) as AppleArtist;
    expect(a.view('top-songs')!.items.single.id, '1');
    expect(a.view('top-songs')!.nextOffset, 10);
    expect(a.view('similar-artists')!.isEmpty, isTrue);
  });

  test('library artists borrow catalogue artwork', () {
    final a = AppleResource.from({
      'id': 'r.1',
      'type': 'library-artists',
      'attributes': {'name': 'Artist'},
      'relationships': {
        'catalog': {
          'data': [
            {'id': '700', 'type': 'artists', 'attributes': {'artwork': artwork()}},
          ],
        },
      },
    }) as AppleArtist;
    expect(a.artwork, isNotNull);
    expect(a.catalogId, '700');
  });

  test('AppleSearchResult groups results and offsets', () {
    final r = AppleSearchResult.from({
      'results': {
        'songs': {'data': [song('1')], 'next': '/v1/catalog/in/search?offset=25&term=x'},
        'albums': {'data': [album('2')]},
        'top': {'data': [song('1'), album('2')]},
      },
    });
    expect(r.songs.items.single.id, '1');
    expect(r.songs.nextOffset, 25);
    expect(r.albums.hasMore, isFalse);
    expect(r.topResults, hasLength(2));
    expect(r.isEmpty, isFalse);
    expect(AppleSearchResult.from({'results': {}}).isEmpty, isTrue);
  });

  test('search suggestions split terms and top results', () {
    final s = AppleSearchSuggestions.from({
      'results': {
        'suggestions': [
          {'kind': 'terms', 'displayTerm': 'arijit singh', 'searchTerm': 'arijit singh'},
          {'kind': 'topResults', 'content': song('9')},
        ],
      },
    });
    expect(s.terms, ['arijit singh']);
    expect(s.topResults.single.id, '9');
  });

  test('charts include regional charts', () {
    final charts = AppleChart.listFrom({
      'results': {
        'songs': [
          {'name': 'Top Songs', 'chart': 'most-played', 'data': [song('1')], 'next': '/v1/catalog/in/charts?offset=25'},
        ],
        'cityCharts': [
          {'name': 'Kochi', 'chart': 'city', 'data': []},
        ],
      },
    });
    expect(charts.map((c) => c.kind), ['songs', 'cityCharts']);
    expect(charts.first.nextOffset, 25);
  });

  test('recommendations read display titles and contents', () {
    final r = AppleRecommendation.listFrom({
      'data': [
        {
          'id': '6-27s5hU6azhJY',
          'attributes': {'title': {'stringForDisplay': 'Made for You'}},
          'relationships': {'contents': {'data': [album('1')]}},
        },
      ],
    });
    expect(r.single.title, 'Made for You');
    expect(r.single.items.single, isA<AppleAlbum>());
  });

  test('unknown resource types are skipped', () {
    expect(AppleResource.listFrom([{'id': '1', 'type': 'music-videos'}, song('2')]).single.id, '2');
  });
}
