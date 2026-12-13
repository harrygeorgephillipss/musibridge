# Apple MusicKit SDK for Android goes here

Download **MusicKit for Android** from Apple (developer.apple.com → MusicKit →
MusicKit for Android; requires an Apple Developer account) and copy both AARs
into this folder, e.g.

    musickit-sdk/mediaplayback-release-<version>.aar
    musickit-sdk/musickitauth-release-<version>.aar

Apple's licence doesn't permit redistributing them, so `*.aar` here is
git-ignored. With the AARs present the plugin compiles `src/musickit`; without
them it compiles `src/nomusickit`, which reports `SDK_UNAVAILABLE` for sign-in
and playback while catalogue browsing keeps working.

The host app must also package the AARs. See `docs/SETUP.md`.
