import 'dart:async';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochy_apple_music/mochy_apple_music.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/fakes.dart';

/// Widget tests drive the real screens against the fake proxy and a mocked
/// native channel. Fixtures carry no artwork so no network image loads.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('app.mochy/apple_music');
  const events = EventChannel('app.mochy/apple_music/events');
  final calls = <MethodCall>[];
  late StreamController<Object?> nativeEvents;
  var nativeState = <String, Object?>{};

  Map<String, Object?> plainSong(String id, String name) => {
    'id': id,
    'type': 'songs',
    'attributes': {
      'name': name,
      'artistName': 'Artist $id',
      'albumName': 'Album',
      'durationInMillis': 180000,
      'playParams': {'id': id, 'kind': 'song'},
    },
  };

  Map<String, Object?> libSong(String id, String name, String catalogId) => {
    'id': id,
    'type': 'library-songs',
    'attributes': {
      'name': name,
      'artistName': 'Me',
      'durationInMillis': 120000,
      'playParams': {'id': id, 'kind': 'song', 'isLibrary': true, 'catalogId': catalogId},
      'dateAdded': '2025-01-02T10:00:00Z',
    },
  };

  setUp(() {
    calls.clear();
    nativeState = {};
    nativeEvents = StreamController<Object?>.broadcast();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(methods, (c) async {
      calls.add(c);
      return switch (c.method) {
        'getCapabilities' => {'sdkAvailable': true, 'queueInsertion': false, 'stationPlayback': false, 'appleMusicAppInstalled': true},
        'getState' => nativeState,
        'isActiveNetworkMetered' => false,
        'getAudioOutput' => {
          'devices': [
            {'kind': 'speaker', 'name': '', 'sampleRates': <int>[], 'channelCounts': <int>[], 'encodings': <String>[]},
          ],
          'outputSampleRate': 48000,
        },
        _ => null,
      };
    });
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (args, sink) {
          nativeEvents.stream.listen(sink.success);
        },
      ),
    );
  });

  FakeTransport transport({required bool connected}) => FakeTransport({
    'me.storefront': (_, _) => {
      'data': [
        {'id': 'in', 'type': 'storefronts'},
      ],
    },
    'catalog.charts': (_, _) => {
      'results': {
        'songs': [
          {
            'chart': 'most-played',
            'name': 'Top Songs',
            'data': [plainSong('1', 'Chart Song')],
          },
        ],
      },
    },
    'catalog.genres': (_, _) => {'data': <Object?>[]},
    'catalog.activities': (_, _) => {'data': <Object?>[]},
    'catalog.liveRadio': (_, _) => {'data': <Object?>[]},
    'me.recommendations': (_, _) => {'data': <Object?>[]},
    'me.recentTracks': (_, _) => {'data': <Object?>[]},
    'me.recentPlayed': (_, _) => {'data': <Object?>[]},
    'me.heavyRotation': (_, _) => {'data': <Object?>[]},
    'me.recentlyAdded': (_, _) => {'data': <Object?>[]},
    'me.recentStations': (_, _) => {'data': <Object?>[]},
    'catalog.search': (p, _) => {
      'results': {
        'songs': {
          'data': [plainSong('5', 'Found Song')],
        },
      },
    },
    'catalog.searchSuggestions': (p, _) => {
      'results': {
        'suggestions': [
          {'kind': 'terms', 'searchTerm': 'found song', 'displayTerm': 'found song'},
        ],
      },
    },
    'catalog.get': (p, _) => {
      'data': [
        {
          'id': '900',
          'type': 'albums',
          'attributes': {
            'name': 'Test Album',
            'artistName': 'Album Artist',
            'releaseDate': '2023-05-01',
            'genreNames': ['Pop'],
            'trackCount': 2,
            'playParams': {'id': '900', 'kind': 'album'},
          },
          'relationships': {
            'tracks': {
              'data': [plainSong('11', 'First Track'), plainSong('12', 'Second Track')],
            },
          },
        },
      ],
    },
    'me.ratings.get': (_, _) => {'data': <Object?>[]},
    'me.library.list': (p, _) => p['type'] == 'songs'
        ? {
            'data': [libSong('i.1', 'Zebra Song', '101'), libSong('i.2', 'Apple Song', '102')],
          }
        : {'data': <Object?>[]},
  });

  Future<AppleMusicModule> module({required bool connected}) => AppleMusicModule.create(
    transport: transport(connected: connected),
    tokenStore: MemoryTokenStore(connected ? 'stored-user-token' : null),
  );

  Widget app(AppleMusicModule m) => AppleMusicScope(
    module: m,
    child: MaterialApp(theme: ThemeData(useMaterial3: true), home: const AppleMusicHome()),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('guest Listen Now offers to connect and still shows catalogue charts', (tester) async {
    final m = await tester.runAsync(() => module(connected: false));
    await tester.pumpWidget(app(m!));
    await settle(tester);
    expect(find.text('Connect Apple Music'), findsWidgets);
    expect(find.text('Chart Song'), findsOneWidget);
    expect(find.text('Listen Now'), findsWidgets);
    expect(find.text('Library'), findsWidgets);
  });

  testWidgets('Library tab asks guests to connect', (tester) async {
    final m = await tester.runAsync(() => module(connected: false));
    await tester.pumpWidget(app(m!));
    await settle(tester);
    await tester.tap(find.text('Library').last);
    await settle(tester);
    expect(find.text('Your library lives here'), findsOneWidget);
  });

  testWidgets('library songs sort, filter and play through MusicKit catalogue ids', (tester) async {
    final m = await tester.runAsync(() => module(connected: true));
    expect(m!.auth.isConnected, isTrue);
    await tester.pumpWidget(app(m));
    await settle(tester);
    await tester.tap(find.text('Library').last);
    await settle(tester);
    await tester.tap(find.text('Songs'));
    await settle(tester);
    expect(find.text('Zebra Song'), findsOneWidget);
    expect(find.text('Apple Song'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.sort_rounded));
    await settle(tester);
    await tester.tap(find.text('Title').last);
    await settle(tester);
    expect(tester.getTopLeft(find.text('Apple Song')).dy, lessThan(tester.getTopLeft(find.text('Zebra Song')).dy));

    await tester.enterText(find.byType(TextField), 'zeb');
    await settle(tester);
    expect(find.text('Apple Song'), findsNothing);
    expect(find.text('Zebra Song'), findsOneWidget);

    await tester.tap(find.text('Zebra Song'));
    await settle(tester);
    final play = calls.lastWhere((c) => c.method == 'playSongs');
    expect((play.arguments as Map)['ids'], ['101']);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('audio settings toggle is real and persisted', (tester) async {
    final m = await tester.runAsync(() => module(connected: true));
    await tester.pumpWidget(
      AppleMusicScope(
        module: m!,
        child: const MaterialApp(home: AudioSettingsScreen()),
      ),
    );
    await settle(tester);
    expect(m.settings.allowCellularStreaming, isTrue);
    await tester.tap(find.text('Stream over Mobile Data'));
    await settle(tester);
    expect(m.settings.allowCellularStreaming, isFalse);
    expect(find.text('Phone speaker'), findsOneWidget);
    expect(find.textContaining('doesn’t let apps select or read it'), findsOneWidget);
  });

  testWidgets('session already playing in the native service is adopted; mini player opens Now Playing', (tester) async {
    nativeState = {
      'event': 'state',
      'status': 'paused',
      'positionMs': 30000,
      'durationMs': 180000,
      'index': 0,
      'shuffle': false,
      'repeat': 'off',
      'queue': [
        {'id': '1', 'title': 'Native Song', 'artist': 'Native Artist', 'durationMs': 180000},
      ],
    };
    final m = await tester.runAsync(() => module(connected: true));
    await tester.pumpWidget(app(m!));
    await settle(tester);
    expect(find.text('Native Song'), findsWidgets);
    await tester.tap(find.text('Native Song').first);
    await settle(tester);
    expect(find.text('Native Artist'), findsWidgets);
    expect(find.text('0:30'), findsOneWidget);
    await tester.tap(find.byTooltip('Play').last); // Now Playing sits above the mini player.
    await settle(tester);
    expect(calls.any((c) => c.method == 'play'), isTrue);
  });

  testWidgets('Browse, Radio and Search tabs render; search shows catalogue results', (tester) async {
    final m = await tester.runAsync(() => module(connected: true));
    await tester.pumpWidget(app(m!));
    await settle(tester);
    for (final tab in ['Browse', 'Radio']) {
      await tester.tap(find.text(tab).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
    }
    expect(find.textContaining('discovery only'), findsOneWidget, reason: 'station playback is unsupported in this fake');
    await tester.tap(find.text('Search').last);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'found');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(find.text('Found Song'), findsWidgets);
  });

  testWidgets('album page lists tracks and plays from the tapped track', (tester) async {
    final m = await tester.runAsync(() => module(connected: true));
    await tester.pumpWidget(
      AppleMusicScope(
        module: m!,
        child: const MaterialApp(home: AlbumScreen(id: '900')),
      ),
    );
    await settle(tester);
    expect(find.text('Test Album'), findsWidgets);
    await tester.scrollUntilVisible(find.text('Second Track'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Second Track'), findsOneWidget);
    await tester.tap(find.text('Second Track'));
    await settle(tester);
    final play = calls.lastWhere((c) => c.method == 'playSongs');
    expect((play.arguments as Map)['ids'], ['11', '12']);
    expect((play.arguments as Map)['startIndex'], 1);
  });
}
