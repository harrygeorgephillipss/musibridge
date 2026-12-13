# Architecture

```
┌──────────────────────────── Mochy (Flutter) ────────────────────────────┐
│  AppleMusicHome (5 tabs, mini player, Now Playing)  ·  Mochy's own UI    │
│                 │                                         │              │
│        AppleMusicRepository ── memo cache          MochyPlayer ◄─────────┤
│                 │                                  (one player, many     │
│        AppleMusicApi (typed ops)                    providers)           │
│                 │                                   │            │       │
│  AppleMusicAuthController                AppleMusicProvider   Mochy's    │
│   (connect, reconnect,                    (MusicProvider)     local      │
│    secure token storage)                        │             provider   │
└───────┬─────────────────────────────────────────┼────────────────────────┘
        │ callable (Firebase Auth + App Check)     │ MethodChannel / EventChannel
        ▼                                          ▼
┌─ Cloud Functions (codebase apple-music) ─┐  ┌─ Kotlin plugin ─────────────────┐
│ appleMusicDeveloperToken: ES256 JWT,      │  │ MochyAppleMusicPlugin           │
│   key in Secret Manager                   │  │ MusicKitEngine ─ Apple's        │
│ appleMusicApi: allow-listed proxy,        │  │   MediaPlayerController (DRM,   │
│   catalogue cache, per-user throttle      │  │   decoding, audio focus)        │
└───────┬───────────────────────────────────┘  │ PlaybackService: MediaSession,  │
        ▼                                      │   notification, foreground svc  │
   api.music.apple.com                         └─────────────────────────────────┘
```

## Principles

* **One player.** `MochyPlayer` is the single control surface (the mini player,
  Now Playing, notification and queue all use it). Each `MusicProvider` owns its own
  audio engine. Starting a different provider stops the previous one, so Mochy's
  local engine and Apple's engine never play at once. Protected Apple audio
  never leaves Apple's SDK: no stream URLs, no `just_audio`/ExoPlayer, no caching.
* **No secrets in the client.** The `.p8` key lives in Secret Manager. The app
  gets short-lived developer tokens from a callable function. The Music User
  Token comes from Apple's sign-in, stays in Android encrypted storage
  (`flutter_secure_storage`), is passed per request and is never logged or
  written to Firestore.
* **Honest capability reporting.** The Kotlin layer checks at runtime what the
  bundled SDK supports (queue insertion and editing; there's no station type).
  The UI shows or hides features from those answers instead of faking them.

## Layers (Dart, `packages/mochy_apple_music/lib/src`)

| Folder | Role |
| --- | --- |
| `domain/` | Typed models for Apple Music API resources (songs, albums, artists, playlists, stations, charts, genres, recommendations, library items, search). Parsing ignores unknown types and tolerates missing fields. |
| `data/` | `AppleMusicTransport` (the callable proxy), `AppleMusicApi` (one typed method per allow-listed operation), error model. |
| `auth/` | `AppleMusicAuthController`: connect, validate, reconnect, disconnect; developer-token refresh; `SecureMusicUserTokenStore`. |
| `repository/` | Page-level data (Listen Now shelves, Browse, details, library pages, sort and filter, playlists, favourites via ratings), with a memo cache keyed per storefront. |
| `engine/` | Provider-neutral playback: `MochyPlayer`, `MusicProvider`, `PlayerSnapshot`, `MochyTrack`. |
| `playback/` | `AppleMusicProvider`, which implements `MusicProvider` over the native bridge. |
| `native/` | `AppleMusicNative`, which wraps the channels, and the error-code mapping. |
| `lyrics/` | `LyricsSource` interface, TTML parser, `NoLyricsSource` (default). |
| `settings/` | `AudioSettings`: mobile-data streaming, artwork data saver. |
| `ui/` | Screens, player, widgets, theme (derives colours from Mochy's `ThemeData`). |

## Native (`packages/mochy_apple_music/android`)

| Source set | Compiled when | Contents |
| --- | --- | --- |
| `src/main` | always | Plugin, engine interface, `PlaybackService`, audio-output and network helpers |
| `src/musickit` | AARs present in `android/musickit-sdk/` | `MusicKitEngine` over Apple's `MediaPlayerController` and `AuthenticationManager` |
| `src/nomusickit` | AARs absent | `UnavailableEngine`, which reports `SDK_UNAVAILABLE` |

Facts found in Apple's SDK bytecode, which decide what the module does:

* `MediaPlayerController` requests and abandons **audio focus** itself and has its own
  `ACTION_AUDIO_BECOMING_NOISY` receiver, wake lock and Wi-Fi lock. `PlaybackService`
  therefore doesn't request focus; a second request from the same app would make
  Apple's player lose focus.
* The SDK has **no MediaSession**. `PlaybackService` provides a framework
  `MediaSession` plus a `Notification.MediaStyle` notification in a
  `mediaPlayback` foreground service. This gives lock-screen, Bluetooth,
  headset and Android Auto/Wear controls.
* `MediaItemType` has `SONG` and `UPLOADED_AUDIO`, and `MediaContainerType` has `ALBUM`
  and `PLAYLIST`. There's **no station type**, so radio stations are browsable but
  not playable.
* The controller reads the developer token when created, so a rotated token is
  applied by recreating the controller when the next queue starts.

## Channel protocol

Methods (`app.mochy/apple_music`): `getCapabilities`, `authorize`, `setTokens`,
`clearTokens`, `playSongs`, `playStation`, `play`, `pause`, `stop`, `next`,
`previous`, `seekTo`, `setShuffle`, `setRepeat`, `insertSongs`, `skipToIndex`,
`removeAt`, `moveItem`, `getState`, `getAudioOutput`, `isActiveNetworkMetered`,
`openAppleMusicApp`.

Events (`app.mochy/apple_music/events`):
`{event: state, status, buffering, positionMs, durationMs, index, shuffle, repeat, queue[]}`
and `{event: error, code, message}`.

Error codes: `USER_CANCELLED`, `NO_SUBSCRIPTION`, `SUBSCRIPTION_EXPIRED`,
`TOKEN_FETCH_ERROR`, `SDK_UNAVAILABLE`, `NOT_AUTHORIZED`, `UNSUPPORTED`,
`NO_ACTIVITY`, `BUSY`, `PLAYBACK_ERROR`, `BAD_ARGUMENTS`.

## Backend (`firebase/functions/src`)

* `apple/developerToken.ts`: ES256 signing with `jose` (`kid` = Key ID,
  `iss` = Team ID), lifetime capped at Apple's maximum, and an in-memory cache
  that re-signs a day before expiry.
* `apple/operations.ts`: the allow-list. Each operation validates its input
  (storefront, IDs, types, limits) and builds the exact Apple request. Personal
  (`me.*`) operations need the Music User Token; catalogue operations don't.
* `apple/client.ts`: calls Apple, caches catalogue GETs (TTL + LRU), retries a GET
  once on 5xx or network errors, never retries writes, and classifies Apple errors
  (`developer_token_rejected`, `music_user_token_invalid`, `rate_limited`, …).
* `apple/handlers.ts`: requires Firebase Auth, applies the per-user token bucket,
  and maps errors to `HttpsError` with a machine-readable `details.reason`.
  Nothing user-specific is logged.
