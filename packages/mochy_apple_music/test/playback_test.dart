import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochy_apple_music/mochy_apple_music.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/fakes.dart';

class RecordingProvider implements MusicProvider {
  RecordingProvider(this.id);

  @override
  final String id;
  final log = <String>[];
  final _c = StreamController<PlayerSnapshot>.broadcast();
  PlayerSnapshot _s = PlayerSnapshot.empty();

  @override
  String get displayName => id;
  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities();
  @override
  PlayerSnapshot get snapshot => _s;
  @override
  Stream<PlayerSnapshot> get snapshots => _c.stream;

  @override
  Future<void> playQueue(List<MochyTrack> tracks, {int startIndex = 0, bool shuffle = false}) async {
    log.add('playQueue:${tracks.length}@$startIndex');
    _s = _s.copyWith(queue: tracks, index: startIndex, status: PlaybackStatus.playing);
    _c.add(_s);
  }

  @override
  Future<void> stop() async => log.add('stop');
  @override
  Future<void> play() async => log.add('play');
  @override
  Future<void> pause() async => log.add('pause');
  @override
  Future<void> next() async => log.add('next');
  @override
  Future<void> previous() async => log.add('previous');
  @override
  Future<void> seek(Duration position) async => log.add('seek');
  @override
  Future<void> setShuffle(bool enabled) async => log.add('shuffle:$enabled');
  @override
  Future<void> setRepeat(RepeatMode mode) async => log.add('repeat:${mode.name}');
  @override
  Future<void> skipTo(int queueIndex) async => log.add('skipTo:$queueIndex');
  @override
  Future<void> insertNext(List<MochyTrack> tracks) async => log.add('insertNext:${tracks.length}');
  @override
  Future<void> append(List<MochyTrack> tracks) async => log.add('append:${tracks.length}');
  @override
  Future<void> removeAt(int queueIndex) async => log.add('removeAt:$queueIndex');
  @override
  Future<void> move(int from, int to) async => log.add('move:$from>$to');
  @override
  Future<void> clearUpNext() async => log.add('clearUpNext');
  @override
  Future<void> dispose() async {}
}

MochyTrack track(String provider, String id) => MochyTrack(providerId: provider, id: id, title: id, artist: 'a');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MochyPlayer', () {
    test('switching providers stops the previous engine first', () async {
      final local = RecordingProvider('mochy_local');
      final apple = RecordingProvider('apple_music');
      final player = MochyPlayer(providers: [local, apple]);
      await player.playQueue([track('mochy_local', '1')]);
      await player.playQueue([track('apple_music', 'x'), track('apple_music', 'y')], startIndex: 1);
      expect(local.log, ['playQueue:1@0', 'stop']);
      expect(apple.log, ['playQueue:2@1']);
      expect(player.activeProvider, same(apple));
      await Future<void>.delayed(Duration.zero);
      expect(player.snapshot.current!.id, 'y');
    });

    test('rejects mixed-provider queues', () {
      final player = MochyPlayer(providers: [RecordingProvider('a'), RecordingProvider('b')]);
      expect(() => player.playQueue([track('a', '1'), track('b', '2')]), throwsArgumentError);
    });

    test('Play Next with nothing playing starts playback', () async {
      final p = RecordingProvider('a');
      final player = MochyPlayer(providers: [p]);
      await player.insertNext([track('a', '1')]);
      await player.insertNext([track('a', '2')]);
      expect(p.log, ['playQueue:1@0', 'insertNext:1']);
    });

    test('repeat cycles off → all → one → off', () async {
      final p = RecordingProvider('a');
      final player = MochyPlayer(providers: [p]);
      await player.playQueue([track('a', '1')]);
      await player.cycleRepeat();
      expect(p.log.last, 'repeat:all');
    });
  });

  test('PlayerSnapshot extrapolates position while playing only', () {
    final t0 = DateTime(2026, 1, 1, 12);
    final s = PlayerSnapshot(
      queue: [track('a', '1')],
      index: 0,
      status: PlaybackStatus.playing,
      position: const Duration(seconds: 10),
      duration: const Duration(seconds: 12),
      updatedAt: t0,
    );
    expect(s.positionAt(t0.add(const Duration(seconds: 1))), const Duration(seconds: 11));
    expect(s.positionAt(t0.add(const Duration(seconds: 5))), const Duration(seconds: 12));
    expect(s.copyWith(status: PlaybackStatus.paused, updatedAt: t0).positionAt(t0.add(const Duration(seconds: 5))), const Duration(seconds: 10));
  });

  group('AppleMusicProvider ↔ native protocol', () {
    const methods = MethodChannel('app.mochy/apple_music');
    const events = EventChannel('app.mochy/apple_music/events');
    final calls = <MethodCall>[];
    late StreamController<Object?> nativeEvents;
    var metered = false;
    var queueInsertion = false;
    var queueEditing = false;

    setUp(() {
      calls.clear();
      metered = false;
      queueInsertion = false;
      queueEditing = false;
      nativeEvents = StreamController<Object?>.broadcast();
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(methods, (c) async {
        calls.add(c);
        return switch (c.method) {
          'getCapabilities' => {'sdkAvailable': true, 'queueInsertion': queueInsertion, 'stationPlayback': false, 'queueEditing': queueEditing},
          'getState' => <String, Object?>{},
          'isActiveNetworkMetered' => metered,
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

    Future<AppleMusicProvider> provider({void Function()? onRejected}) async {
      final p = AppleMusicProvider(
        native: AppleMusicNative(),
        settings: await AudioSettings.load(),
        ensureAuthorized: () async {},
        onAuthorizationRejected: onRejected,
      );
      await p.initialize();
      return p;
    }

    List<MochyTrack> songs(int n) => [for (var i = 0; i < n; i++) (AppleResource.from(song('$i', name: 'S$i')) as AppleTrack).toMochyTrack()];

    test('plays catalogue ids through MusicKit', () async {
      final p = await provider();
      await p.playQueue(songs(3), startIndex: 1);
      final play = calls.lastWhere((c) => c.method == 'playSongs');
      expect(play.arguments, {
        'ids': ['0', '1', '2'],
        'startIndex': 1,
        'shuffle': false,
        'playWhenReady': true,
      });
      expect(p.snapshot.status, PlaybackStatus.loading);
      expect(p.snapshot.current!.title, 'S1');
    });

    test('mirrors native state and keeps rich metadata for known ids', () async {
      final p = await provider();
      await p.playQueue(songs(2));
      nativeEvents.add({
        'event': 'state',
        'status': 'playing',
        'positionMs': 1500,
        'durationMs': 200000,
        'index': 1,
        'shuffle': true,
        'repeat': 'one',
        'queue': [
          {'id': '1', 'title': 'native title'},
          {'id': '0'},
          {'id': '99', 'title': 'Unknown to Flutter', 'artist': 'X', 'durationMs': 1000},
        ],
      });
      await Future<void>.delayed(Duration.zero);
      expect(p.snapshot.status, PlaybackStatus.playing);
      expect(p.snapshot.current!.title, 'S0');
      expect(p.snapshot.current!.artwork, isNotNull);
      expect(p.snapshot.queue.last.title, 'Unknown to Flutter');
      expect(p.snapshot.shuffle, isTrue);
      expect(p.snapshot.repeat, RepeatMode.one);
      expect(p.snapshot.position, const Duration(milliseconds: 1500));
    });

    test('uses Apple’s own queue editing when the SDK supports it', () async {
      queueEditing = true;
      queueInsertion = true;
      final p = await provider();
      await p.playQueue(songs(4));
      nativeEvents.add({
        'event': 'state',
        'status': 'playing',
        'index': 0,
        'queue': [
          for (var i = 0; i < 4; i++) {'id': '$i'},
        ],
      });
      await Future<void>.delayed(Duration.zero);
      calls.clear();
      await p.skipTo(2);
      await p.removeAt(3);
      await p.move(1, 2);
      await p.clearUpNext();
      final ops = calls.where((c) => c.method != 'isActiveNetworkMetered').toList();
      expect(ops.map((c) => c.method), ['skipToIndex', 'removeAt', 'moveItem', 'removeAt']);
      expect(ops[0].arguments, {'index': 2});
      expect(ops[2].arguments, {'from': 1, 'to': 2});
      expect([for (final c in ops.skip(3)) (c.arguments as Map)['index']], [3], reason: 'after skipping to index 2 only the last song is up next');
      expect(calls.where((c) => c.method == 'playSongs'), isEmpty, reason: 'no queue rebuild needed');
      expect(p.capabilities.notes, isEmpty);
    });

    test('blocks playback on mobile data when the user turned it off', () async {
      final p = await provider();
      final settings = await AudioSettings.load();
      await settings.setAllowCellularStreaming(false);
      final blocked = AppleMusicProvider(native: AppleMusicNative(), settings: settings, ensureAuthorized: () async {});
      metered = true;
      await expectLater(
        blocked.playQueue(songs(1)),
        throwsA(isA<AppleMusicException>().having((e) => e.kind, 'kind', AppleMusicErrorKind.cellularBlocked)),
      );
      expect(calls.where((c) => c.method == 'playSongs'), isEmpty);
      await p.dispose();
    });

    test('queue edits rebuild the native queue at the current position', () async {
      final p = await provider();
      await p.playQueue(songs(4), startIndex: 1);
      nativeEvents.add({
        'event': 'state',
        'status': 'paused',
        'positionMs': 42000,
        'index': 1,
        'queue': [
          for (var i = 0; i < 4; i++) {'id': '$i'},
        ],
      });
      await Future<void>.delayed(Duration.zero);
      await p.removeAt(3);
      final rebuild = calls.lastWhere((c) => c.method == 'playSongs');
      expect(rebuild.arguments, {
        'ids': ['0', '1', '2'],
        'startIndex': 1,
        'startPositionMs': 42000,
        'shuffle': false,
        'playWhenReady': false,
      });
      expect(() => p.removeAt(1), throwsA(isA<UnsupportedPlaybackOperation>()));

      await p.move(0, 2);
      expect((calls.lastWhere((c) => c.method == 'playSongs').arguments as Map)['ids'], ['1', '2', '0']);
      expect((calls.lastWhere((c) => c.method == 'playSongs').arguments as Map)['startIndex'], 0);
    });

    test('uses native queue insertion when the SDK exposes it', () async {
      queueInsertion = true;
      final p = await provider();
      await p.playQueue(songs(1));
      await p.insertNext(songs(2));
      expect(calls.last.method, 'insertSongs');
      expect(calls.last.arguments, {
        'ids': ['0', '1'],
        'afterCurrent': true,
      });
      expect(p.capabilities.notes.any((n) => n.startsWith('Play Next')), isFalse);
    });

    test('native authorization errors ask the user to reconnect', () async {
      var rejected = false;
      final p = await provider(onRejected: () => rejected = true);
      nativeEvents.add({'event': 'error', 'code': 'NOT_AUTHORIZED', 'message': 'x'});
      await Future<void>.delayed(Duration.zero);
      expect(rejected, isTrue);
      expect(p.snapshot.status, PlaybackStatus.error);
    });

    test('stations are refused when the SDK lacks station support', () async {
      final p = await provider();
      await expectLater(p.playStation('ra.1'), throwsA(isA<AppleMusicException>()));
      expect(calls.where((c) => c.method == 'playStation'), isEmpty);
    });
  });
}
