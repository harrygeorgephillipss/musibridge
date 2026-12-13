# musibridge
Android media bridge integration for WebView music controllers

## Mochy · Apple Music module

This repository also contains the Apple Music integration for the Mochy app:

| Path | What |
| --- | --- |
| [`firebase/`](firebase) | Cloud Functions v2 (TypeScript, codebase `apple-music`): ES256 developer tokens from Secret Manager and an allow-listed Apple Music API proxy with App Check, caching and per-user rate limits |
| [`packages/mochy_apple_music/`](packages/mochy_apple_music) | Flutter plugin package: models, API client, auth, repositories, unified player provider, the full Apple Music UI, and the Kotlin MusicKit bridge with MediaSession and notification |
| [`docs/`](docs) | [Setup](docs/SETUP.md) · [Integration](docs/INTEGRATION.md) · [Architecture](docs/ARCHITECTURE.md) · [Testing](docs/TESTING.md) · [Limitations](docs/LIMITATIONS.md) |
