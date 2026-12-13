# Testing

## Automated (run in CI or locally)

| Suite | Command | What it covers |
| --- | --- | --- |
| Backend unit tests (31) | `cd firebase/functions && npm ci && npm test` | ES256 token signing and claims, lifetime cap, PEM handling, token cache; every allow-listed operation's validation and request shape; Apple client caching, retries, error classification |
| Backend type check | `npm run typecheck` | Strict TypeScript |
| Flutter analysis | `cd packages/mochy_apple_music && flutter analyze` | Strict casts and raw types, lints |
| Flutter tests (53) | `flutter test` | Model parsing; auth flows (connect, cancel, no subscription, token rejection, reconnect, disconnect); the unified player switching providers; the native protocol (queue rebuilds, native insertion and editing, mobile-data guard, station refusal); TTML lyrics; repository paging, sorting, filtering, favourites; **widget tests** of Listen Now (guest), Library (sort, filter, play), Search, Browse, Radio, Album, Audio settings, and the mini player → Now Playing |
| Kotlin type check | `tool/check_android_kotlin.sh` | Compiles both native variants with kotlinc against Android, Flutter and (when present) Apple's SDK classes, with warnings as errors |

The Kotlin check doesn't replace a Gradle build: it doesn't run AGP, merge
manifests or process resources. Run `flutter build apk` in Mochy as well.

## Manual test plan (physical Android device)

Prerequisites: SETUP.md steps 1–6 done, the Apple Music app installed,
a subscribed Apple Account, and a release or profile build.

### Sign-in
1. Library tab while disconnected → "Your library lives here" → Connect.
2. **Continue with Apple Music** → Apple's sign-in opens in the Apple Music app →
   approve → you return to Mochy and the Library tab loads your playlists.
3. Repeat and press Back in Apple's flow → you're back on the Connect screen
   with no error (a cancel isn't an error), and nothing is stored.
4. With an Apple Account without a subscription → the "Apple Music subscription
   needed" screen → **Open Apple Music** opens the app or its Play Store page.
5. Uninstall Apple Music → Connect → "Install the Apple Music app from Google
   Play first" with **Get Apple Music**, which opens its Play Store page.
6. Account → Disconnect → playback stops, the library disappears, and the Connect card returns.
7. Revoke Mochy's access from the Apple Account → the next library call shows
   "Reconnect Apple Music".

### Playback
8. Play an album → audio starts; the mini player shows title, artist and artwork.
9. Open Now Playing: scrub, pause, resume, next, previous, shuffle, repeat (off → all → one).
10. Lock the screen → lock-screen controls work; the notification shows artwork
    and previous / play-pause / next.
11. Bluetooth headphones: play/pause and next buttons work; disconnecting pauses playback (Apple's SDK).
12. Unplug wired headphones while playing → playback pauses.
13. Phone call or another app playing audio → Apple Music pauses, then resumes
    or stays paused as Android's audio-focus rules say.
14. Swipe Mochy away from Recents while playing → playback continues; reopening
    Mochy shows the same song in the mini player.
15. Pause, then swipe the notification away → the service stops.
16. Queue: Play Next and Add to Queue from a song menu; reorder; swipe to remove;
    clear Up Next. With queue editing supported there's no gap; without it, a
    short gap, and the queue sheet shows the note.
17. Turn off "Stream over Mobile Data", switch to mobile data → playing shows the
    message and doesn't start.
18. Radio: stations open their pages; the notice explains they can't be played.

### Catalogue and library
19. Listen Now shelves; Browse genres → genre page → chart "See All" (pagination).
20. Search: suggestions while typing, results by type, the Your Library scope, recent searches.
21. Artist page sections, "See All" pages, similar artists.
22. Library: Songs list sort (Recently Added / Title / Artist), the filter field,
    scrolling loads more pages.
23. New Playlist → name it → add a song through the menu → it shows in Apple
    Music on another device.
24. Favourite a song in Now Playing → it shows as loved in Apple Music.

### Audio info
25. Now Playing → Audio Info: catalogue formats for the song, and the output device
    (speaker / Bluetooth / USB DAC) with the rates Android reports.

### Privacy checks
26. `adb logcat | grep -i token` during sign-in and playback → no token values.
27. Firestore → no documents written under `users/*/appleMusic`.
