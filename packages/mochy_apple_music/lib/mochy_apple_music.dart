/// Mochy · Apple Music module.
///
/// Entry points:
///  * [AppleMusicModule.create] — wire the module once at start-up.
///  * [AppleMusicScope] — expose it to widgets.
///  * [AppleMusicHome] — the full Apple Music experience (Listen Now, Browse,
///    Radio, Search, Library) with mini player and Now Playing.
///  * [MochyPlayer] / [MusicProvider] — the unified player shared with Mochy's
///    local music engine.
library;

export 'src/apple_music_module.dart';
export 'src/auth/apple_music_auth.dart';
export 'src/auth/token_store.dart';
export 'src/data/apple_music_api.dart';
export 'src/data/errors.dart';
export 'src/data/transport.dart';
export 'src/domain/models.dart';
export 'src/engine/mochy_player.dart';
export 'src/engine/music_provider.dart';
export 'src/engine/playback_models.dart';
export 'src/lyrics/lyrics.dart';
export 'src/native/apple_music_native.dart' show AppleMusicNative, NativeCapabilities, AudioOutputInfo, AudioOutputDevice;
export 'src/playback/apple_music_provider.dart';
export 'src/playback/apple_tracks.dart';
export 'src/repository/apple_music_repository.dart';
export 'src/repository/search_history.dart';
export 'src/settings/audio_settings.dart';
export 'src/ui/apple_music_home.dart';
export 'src/ui/theme/am_theme.dart';
export 'src/ui/player/mini_player.dart' show MiniPlayer;
export 'src/ui/player/now_playing_screen.dart' show NowPlayingScreen;
export 'src/ui/screens/account_screen.dart' show AccountScreen;
export 'src/ui/screens/audio_settings_screen.dart' show AudioSettingsScreen;
export 'src/ui/screens/connect_screen.dart' show ConnectScreen;
export 'src/ui/screens/album_screen.dart' show AlbumScreen;
export 'src/ui/screens/artist_screen.dart' show ArtistScreen;
export 'src/ui/screens/playlist_screen.dart' show PlaylistScreen;
