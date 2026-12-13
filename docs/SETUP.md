# Setup: Apple Music in Mochy

The steps below take the module from this repository to a signed-in Apple Music
session on an Android phone. Steps marked **(Apple)** need your Apple Developer
account; steps marked **(device)** need a physical Android phone.

## 0. Prerequisites

| What | Why |
| --- | --- |
| Apple Developer Program membership **(Apple)** | MusicKit key and the MusicKit for Android SDK |
| Mochy's Firebase project on the Blaze plan | Cloud Functions v2 and Secret Manager |
| Firebase CLI 14+ and Node.js 22 | Build and deploy `firebase/functions` |
| Flutter (the version Mochy already uses; tested here with 3.50.3) | The `mochy_apple_music` package |
| An Android phone with the **Apple Music app** installed **(device)** | Apple's Android sign-in runs through that app |
| An Apple Account with an active Apple Music subscription | Full-length playback |

## 1. Create the MusicKit key (Apple)

1. developer.apple.com → Certificates, Identifiers & Profiles → **Identifiers** →
   add a **Media ID** (for example `media.app.mochy`) with **MusicKit** enabled.
2. **Keys** → add a key with **Media Services (MusicKit…)** enabled, linked to
   that Media ID. Download the `.p8` file. Apple lets you download it **once**.
3. Note the **Key ID** (10 characters) and your **Team ID** (10 characters,
   shown under Membership).

Keep the `.p8` file out of every repository. `*.p8` is git-ignored here.

## 2. Store the secrets in Secret Manager

From `firebase/` with your project selected (`firebase use <project-id>`):

```bash
firebase functions:secrets:set APPLE_TEAM_ID      # paste the 10-character Team ID
firebase functions:secrets:set APPLE_KEY_ID       # paste the 10-character Key ID
firebase functions:secrets:set APPLE_PRIVATE_KEY --data-file AuthKey_XXXXXXXXXX.p8
```

The private key exists only in Secret Manager. It is never sent to the app; the
app only receives signed developer tokens, which are short-lived (30 days by
default; Apple's maximum is about 6 months).

Optional, non-secret parameters (`firebase/functions/.env.example`):

| Parameter | Default | Meaning |
| --- | --- | --- |
| `APPLE_MUSIC_REGION` | `asia-south1` | Functions region. Pass the same value to `AppleMusicModule.create(functionsRegion: ...)`. |
| `APPLE_MUSIC_TOKEN_TTL_DAYS` | `30` | Developer-token lifetime, clamped to 2–180 days. |

## 3. Deploy the functions

The functions live in their own codebase (`apple-music`), so deploying them
never touches Mochy's existing functions.

```bash
cd firebase/functions
npm ci
npm test                 # 31 unit tests
cd ..
firebase deploy --only functions:apple-music
```

If Mochy already has a `firebase.json`, add this repository's codebase entry
to its `functions` array instead of deploying from `firebase/`:

```json
{ "source": "path/to/musibridge/firebase/functions", "codebase": "apple-music", "runtime": "nodejs22",
  "predeploy": ["npm --prefix \"$RESOURCE_DIR\" run build"] }
```

**Firestore rules:** the module stores nothing in Firestore. The file
`firebase/firestore.rules.snippet` holds an optional deny rule for a reserved
path. Copy its inner `match` block into Mochy's existing `firestore.rules`.
Don't deploy the snippet on its own: a rules deploy replaces the whole ruleset.

This deploys two callable functions, both requiring Firebase Auth and App Check:

* `appleMusicDeveloperToken` returns `{ token, expiresAt }`.
* `appleMusicApi` is an allow-listed proxy for Apple Music API operations, with
  catalogue caching and per-user rate limiting.

## 4. App Check

Both functions set `enforceAppCheck: true`, so calls without a valid App Check
token fail. In Mochy:

1. Add `firebase_app_check` (if Mochy doesn't use it already) and activate it
   right after `Firebase.initializeApp`. Use the **Play Integrity** provider for
   release builds and the **debug** provider for development. The parameter
   names differ between `firebase_app_check` versions, so follow the FlutterFire
   App Check docs for the version in Mochy's lockfile.
2. Register the app for Play Integrity in Firebase console → App Check.
3. For debug builds, register the debug token printed in logcat under
   App Check → Apps → Manage debug tokens.

## 5. Add Apple's MusicKit SDK for Android (Apple)

1. Download **MusicKit for Android** from Apple's developer site.
2. Copy both AARs (`mediaplayback-release-*.aar`, `musickitauth-release-*.aar`)
   into `packages/mochy_apple_music/android/musickit-sdk/`. They're git-ignored
   because Apple's licence doesn't allow redistributing them. To keep them
   elsewhere, set `mochyMusicKitDir=/abs/path` in Mochy's `android/gradle.properties`.
3. Package them in Mochy's **app** module (`android/app/build.gradle.kts`).
   Android libraries can't bundle local AARs, so the plugin only compiles
   against them:

   ```kotlin
   dependencies {
       implementation(fileTree(mapOf(
           "dir" to "<path-to>/packages/mochy_apple_music/android/musickit-sdk",
           "include" to listOf("*.aar"),
       )))
   }
   ```

4. Check the ABIs Apple ships (`unzip -l mediaplayback-release-*.aar | grep jni/`).
   The SDK's native library must exist for the device's ABI. Older SDK releases
   ship only `armeabi-v7a`, which doesn't run on 64-bit-only phones (Pixel 7 and
   later). If Mochy sets `abiFilters`, include the ABIs Apple ships.

The Gradle log shows which build you got:

```
mochy_apple_music: building with Apple MusicKit SDK (mediaplayback-release-….aar, musickitauth-release-….aar)
```

Without the AARs the build still succeeds. Catalogue browsing works, while
sign-in and playback report "This build doesn't include Apple's MusicKit SDK".

## 6. Add the package to Mochy

`pubspec.yaml`:

```yaml
dependencies:
  mochy_apple_music:
    path: ../musibridge/packages/mochy_apple_music   # or a git dependency on this repository
```

Composition at start-up, after Firebase, Firebase Auth and App Check are set up:

```dart
final player = MochyPlayer(providers: [mochyLocalProvider]); // Mochy's existing local engine, see INTEGRATION.md
final appleMusic = await AppleMusicModule.create(player: player, functionsRegion: 'asia-south1');

runApp(AppleMusicScope(module: appleMusic, child: const MochyApp()));
```

Open the Apple Music experience from anywhere in Mochy:

```dart
Navigator.of(context).push(AppleMusicHome.route());
```

The functions reject callers without a Firebase Auth user. Any sign-in method
Mochy uses works, Firebase anonymous auth included, so sign the user in before
opening Apple Music.

## 7. Build and run

```bash
cd packages/mochy_apple_music
flutter pub get
flutter analyze
flutter test                       # 53 tests
tool/check_android_kotlin.sh       # optional: type-checks the Kotlin without Gradle

cd <mochy>
flutter run --release              # (device) MusicKit playback needs a real phone, not an emulator
```

Then follow the manual test plan in [TESTING.md](TESTING.md).
