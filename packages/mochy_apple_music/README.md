# mochy_apple_music

Apple Music for Mochy: a Flutter plugin package with the Apple Music UI
(Listen Now, Browse, Radio, Search, Library, detail pages, mini player,
Now Playing, queue, lyrics, audio info), a provider for Mochy's unified
player, and an Android native layer over Apple's MusicKit SDK for Android.

It works with the Firebase functions in [`../../firebase`](../../firebase).
They sign developer tokens and proxy the Apple Music API.

```dart
final appleMusic = await AppleMusicModule.create(player: mochyPlayer);
runApp(AppleMusicScope(module: appleMusic, child: const MochyApp()));
// …
Navigator.of(context).push(AppleMusicHome.route());
```

* Setup: [`docs/SETUP.md`](../../docs/SETUP.md)
* Wiring into Mochy's player: [`docs/INTEGRATION.md`](../../docs/INTEGRATION.md)
* Design: [`docs/ARCHITECTURE.md`](../../docs/ARCHITECTURE.md)
* Tests and the device test plan: [`docs/TESTING.md`](../../docs/TESTING.md)
* Platform limits: [`docs/LIMITATIONS.md`](../../docs/LIMITATIONS.md)

Apple's MusicKit AARs aren't included (Apple's licence); see
[`android/musickit-sdk/README.md`](android/musickit-sdk/README.md).
