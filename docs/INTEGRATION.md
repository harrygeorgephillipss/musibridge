# Integrating with Mochy's existing player

Mochy's source wasn't available while this module was built, so it doesn't
modify any Mochy file. Mochy keeps its local music engine. To share one player
UI and avoid two engines playing at once, wrap that engine in a
`MusicProvider` and register both providers on one `MochyPlayer`.

## 1. Adapter for Mochy's local engine

Below is a skeleton. Every `TODO` calls into Mochy's existing engine, whose API
this repository can't see. Fill them in with Mochy's real calls; don't leave the
skeleton in place.

```dart
import 'dart:async';
import 'package:mochy_apple_music/mochy_apple_music.dart';

class MochyLocalProvider implements MusicProvider {
  MochyLocalProvider(this._engine);
  final MochyLocalEngine _engine; // TODO: Mochy's existing local player type.

  final _snapshots = StreamController<PlayerSnapshot>.broadcast();
  PlayerSnapshot _snapshot = PlayerSnapshot.empty();

  @override
  String get id => 'mochy_local';
  @override
  String get displayName => 'On this device';
  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        canInsertNext: true, canAppend: true, canRemove: true, canReorder: true, canClearUpNext: true);
  @override
  PlayerSnapshot get snapshot => _snapshot;
  @override
  Stream<PlayerSnapshot> get snapshots => _snapshots.stream;

  // TODO: subscribe to the engine's state and emit PlayerSnapshots:
  //   _snapshot = PlayerSnapshot(providerId: id, queue: ..., index: ..., status: ...,
  //       position: ..., duration: ..., shuffle: ..., repeat: ..., updatedAt: DateTime.now());
  //   _snapshots.add(_snapshot);

  @override
  Future<void> playQueue(List<MochyTrack> tracks, {int startIndex = 0, bool shuffle = false}) =>
      throw UnimplementedError('TODO: map MochyTrack.id to local files and start the engine');
  @override
  Future<void> stop() => throw UnimplementedError('TODO: stop and release audio focus');
  // … play, pause, next, previous, seek, setShuffle, setRepeat, skipTo,
  // insertNext, append, removeAt, move, clearUpNext, dispose: forward each call
  // to the engine.
}
```

Use `MochyTrack.providerId = 'mochy_local'` for local tracks. `MochyPlayer`
routes each queue to the provider named in its tracks. A queue may not mix
providers, because each engine plays only its own content.

## 2. Composition

```dart
final player = MochyPlayer(providers: [MochyLocalProvider(existingEngine)]);
final appleMusic = await AppleMusicModule.create(player: player);
runApp(AppleMusicScope(module: appleMusic, child: const MochyApp()));
```

* `MochyPlayer.playQueue` stops the active provider before another one starts.
* If Apple Music was already playing in the background when Mochy started,
  `AppleMusicModule.create` adopts it, and the mini player shows it straight away.

## 3. One media notification at a time

Apple Music playback uses this package's `PlaybackService`, which has its own
MediaSession and notification. If Mochy's local engine has one too (for example
through `audio_service`), its `stop()` must stop that session and remove its
notification. Otherwise two media notifications show after switching sources.

## 4. Using Apple Music from Mochy's own screens

```dart
final am = AppleMusicScope.of(context);
final results = await am.api.search('ilaiyaraaja', types: const ['songs']);
final queue = playableQueue(results.songs.items);   // skips songs that aren't playable
await am.player.playQueue(queue.tracks, startIndex: queue.startIndex);
```

Exported screens can be pushed from Mochy's navigation: `AppleMusicHome`,
`AlbumScreen`, `ArtistScreen`, `PlaylistScreen`, `NowPlayingScreen`,
`ConnectScreen`, `AccountScreen` and `AudioSettingsScreen`.

## 5. Theme

The UI reads colours from Mochy's `ThemeData` (`colorScheme.primary` becomes the
accent; light and dark both work). To override, add an `AmTheme` extension to
Mochy's theme.

## 6. Lyrics

Apple's public API doesn't provide lyrics to third-party apps, so the module ships
`NoLyricsSource`, and the Lyrics button explains that no lyrics are available.
If Mochy licenses lyrics (for example from Musixmatch), implement
`LyricsSource.lyricsFor(AppleTrack)` and pass it as
`AppleMusicModule.create(lyrics: ...)`. `parseTtmlLyrics` handles TTML with
`begin`/`end` timings, and the view syncs lines to playback.
