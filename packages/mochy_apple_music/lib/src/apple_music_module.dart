import 'package:flutter/widgets.dart';

import 'auth/apple_music_auth.dart';
import 'auth/token_store.dart';
import 'data/apple_music_api.dart';
import 'data/transport.dart';
import 'engine/mochy_player.dart';
import 'lyrics/lyrics.dart';
import 'native/apple_music_native.dart';
import 'playback/apple_music_provider.dart';
import 'repository/apple_music_repository.dart';
import 'repository/search_history.dart';
import 'settings/audio_settings.dart';

/// Composition root for the Apple Music module. Mochy creates one at start-up
/// (after Firebase.initializeApp, Firebase Auth and App Check) and exposes it
/// with [AppleMusicScope].
///
/// ```dart
/// final module = await AppleMusicModule.create(player: mochyPlayer);
/// runApp(AppleMusicScope(module: module, child: MochyApp()));
/// ```
class AppleMusicModule {
  AppleMusicModule._({
    required this.auth,
    required this.api,
    required this.repository,
    required this.player,
    required this.provider,
    required this.settings,
    required this.searchHistory,
    required this.lyrics,
    required this.native,
  });

  final AppleMusicAuthController auth;
  final AppleMusicApi api;
  final AppleMusicRepository repository;

  /// Mochy's unified player. The Apple Music provider is registered on it.
  final MochyPlayer player;
  final AppleMusicProvider provider;
  final AudioSettings settings;
  final SearchHistory searchHistory;
  final LyricsSource lyrics;
  final AppleMusicNative native;

  /// Builds and initialises the module.
  ///
  /// * [player]: pass Mochy's existing [MochyPlayer] (with its local-music
  ///   provider registered) so both sources share one player. If omitted, a
  ///   player containing only Apple Music is created.
  /// * [transport]: defaults to the `appleMusicApi` callable function.
  /// * [lyrics]: a licensed [LyricsSource]; defaults to none.
  static Future<AppleMusicModule> create({
    MochyPlayer? player,
    AppleMusicTransport? transport,
    String functionsRegion = 'asia-south1',
    LyricsSource lyrics = const NoLyricsSource(),
    MusicUserTokenStore? tokenStore,
    AppleMusicNative? native,
  }) async {
    final t = transport ?? CloudFunctionsTransport(region: functionsRegion);
    final n = native ?? AppleMusicNative();
    final auth = AppleMusicAuthController(transport: t, native: n, tokenStore: tokenStore);
    final api = AppleMusicApi(t, auth);
    final settings = await AudioSettings.load();
    final history = await SearchHistory.load();
    final provider = AppleMusicProvider(
      native: n,
      settings: settings,
      ensureAuthorized: auth.ensureAuthorized,
      onAuthorizationRejected: auth.onAuthorizationRejected,
    );
    final p = player ?? MochyPlayer();
    p.register(provider);
    final repo = AppleMusicRepository(api);
    auth.onDisconnected = () {
      repo.clearPersonal();
      if (identical(p.activeProvider, provider)) p.stop();
    };
    await provider.initialize();
    await auth.initialize();
    await p.adoptIfPlaying(provider);
    return AppleMusicModule._(
      auth: auth,
      api: api,
      repository: repo,
      player: p,
      provider: provider,
      settings: settings,
      searchHistory: history,
      lyrics: lyrics,
      native: n,
    );
  }
}

/// Makes the [AppleMusicModule] available to the widget tree.
class AppleMusicScope extends InheritedWidget {
  const AppleMusicScope({super.key, required this.module, required super.child});

  final AppleMusicModule module;

  static AppleMusicModule? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppleMusicScope>()?.module;

  static AppleMusicModule of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppleMusicScope>();
    assert(scope != null, 'AppleMusicScope is missing above this widget.');
    return scope!.module;
  }

  @override
  bool updateShouldNotify(AppleMusicScope oldWidget) => !identical(module, oldWidget.module);
}
