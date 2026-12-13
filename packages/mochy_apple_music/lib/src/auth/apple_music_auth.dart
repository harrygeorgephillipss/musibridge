
import 'package:flutter/foundation.dart';

import '../data/apple_music_api.dart';
import '../data/errors.dart';
import '../data/transport.dart';
import '../domain/json.dart';
import '../domain/models.dart';
import '../native/apple_music_native.dart';
import 'token_store.dart';

enum AppleMusicConnection {
  /// Reading the stored authorization at start-up.
  checking,

  /// Not connected (never connected, cancelled, or disconnected).
  disconnected,

  /// Apple's sign-in flow is open.
  connecting,

  connected,

  /// A token exists but Apple rejected it (expired, revoked, or subscription ended).
  reconnectRequired,
}

/// Owns the Apple Music authorization lifecycle: developer token, the official
/// MusicKit sign-in flow, the Music User Token, storefront and subscription state.
class AppleMusicAuthController extends ChangeNotifier implements AppleMusicSessionContext {
  AppleMusicAuthController({
    required AppleMusicTransport transport,
    required AppleMusicNative native,
    MusicUserTokenStore? tokenStore,
    String? fallbackStorefront,
  })  : _transport = transport,
        _native = native,
        _store = tokenStore ?? SecureMusicUserTokenStore(),
        _storefront = fallbackStorefront ?? _deviceStorefront();

  final AppleMusicTransport _transport;
  final AppleMusicNative _native;
  final MusicUserTokenStore _store;

  AppleMusicConnection _connection = AppleMusicConnection.checking;
  AppleSubscriptionState _subscription = AppleSubscriptionState.unknown;
  AppleMusicException? _lastError;
  String _storefront;
  String? _userToken;
  DeveloperTokenResponse? _devToken;

  /// Called on disconnect so the active Apple Music playback stops.
  VoidCallback? onDisconnected;

  AppleMusicConnection get connection => _connection;
  AppleSubscriptionState get subscription => _subscription;
  AppleMusicException? get lastError => _lastError;
  bool get isConnected => _connection == AppleMusicConnection.connected;

  @override
  String get storefront => _storefront;

  @override
  Future<String?> musicUserToken() async => _connection == AppleMusicConnection.connected ? _userToken : null;

  static String _deviceStorefront() {
    final cc = PlatformDispatcher.instance.locale.countryCode?.toLowerCase();
    return (cc != null && RegExp(r'^[a-z]{2}$').hasMatch(cc)) ? cc : 'us';
  }

  void _set({AppleMusicConnection? connection, AppleSubscriptionState? subscription, AppleMusicException? error, bool clearError = false}) {
    if (connection != null) _connection = connection;
    if (subscription != null) _subscription = subscription;
    if (clearError) _lastError = null;
    if (error != null) _lastError = error;
    notifyListeners();
  }

  /// Restores a saved authorization. Safe to call on every app start.
  Future<void> initialize() async {
    final saved = await _store.read();
    if (saved == null || saved.isEmpty) {
      _set(connection: AppleMusicConnection.disconnected);
      return;
    }
    _userToken = saved;
    try {
      await _pushTokensToNative();
      await _validate();
      _set(connection: AppleMusicConnection.connected, subscription: AppleSubscriptionState.active, clearError: true);
    } on AppleMusicException catch (e) {
      if (e.kind == AppleMusicErrorKind.authorizationRequired) {
        _set(connection: AppleMusicConnection.reconnectRequired, error: e);
      } else if (e.kind == AppleMusicErrorKind.network || e.kind == AppleMusicErrorKind.rateLimited) {
        // Offline at launch: keep the saved authorization and retry on next request.
        _set(connection: AppleMusicConnection.connected, error: e);
      } else {
        _set(connection: AppleMusicConnection.disconnected, error: e);
      }
    }
  }

  /// Opens Apple's MusicKit sign-in. Mochy never receives the Apple ID password.
  Future<void> connect() async {
    if (_connection == AppleMusicConnection.connecting) return;
    _set(connection: AppleMusicConnection.connecting, clearError: true);
    try {
      final dev = await _developerToken(forceRefresh: true);
      final token = await _native.authorize(dev.token, startScreenMessage: 'Connect Apple Music to play your music in Mochy.');
      _userToken = token;
      await _pushTokensToNative();
      await _validate();
      await _store.write(token);
      _set(connection: AppleMusicConnection.connected, subscription: AppleSubscriptionState.active, clearError: true);
    } on AppleMusicException catch (e) {
      _userToken = null;
      final sub = switch (e.detail) {
        'NO_SUBSCRIPTION' => AppleSubscriptionState.noSubscription,
        'SUBSCRIPTION_EXPIRED' => AppleSubscriptionState.expired,
        _ => null,
      };
      _set(
        connection: AppleMusicConnection.disconnected,
        subscription: sub,
        error: e.kind == AppleMusicErrorKind.cancelled ? null : e,
      );
      if (e.kind != AppleMusicErrorKind.cancelled) rethrow;
    }
  }

  /// Forgets the Music User Token on this device and stops Apple Music playback.
  /// (Users revoke Mochy's access entirely from their Apple Account settings.)
  Future<void> disconnect() async {
    onDisconnected?.call();
    _userToken = null;
    await _store.delete();
    try {
      await _native.clearTokens();
    } on AppleMusicException {
      // Non-Android: nothing native to clear.
    }
    _set(connection: AppleMusicConnection.disconnected, subscription: AppleSubscriptionState.unknown, clearError: true);
  }

  /// Used by the player before any playback command that starts audio.
  Future<void> ensureAuthorized() async {
    if (_connection != AppleMusicConnection.connected || _userToken == null) {
      throw const AppleMusicException(AppleMusicErrorKind.authorizationRequired, 'Connect Apple Music to play full songs.');
    }
    final dev = _devToken;
    if (dev == null || dev.expiresAt.difference(DateTime.now().toUtc()) < const Duration(days: 2)) {
      await _pushTokensToNative();
    }
  }

  @override
  void onAuthorizationRejected() {
    if (_connection == AppleMusicConnection.connected) {
      _set(
        connection: AppleMusicConnection.reconnectRequired,
        error: const AppleMusicException(AppleMusicErrorKind.authorizationRequired,
            'Your Apple Music connection has expired or was revoked. Reconnect to continue.'),
      );
    }
  }

  Future<DeveloperTokenResponse> _developerToken({bool forceRefresh = false}) async {
    final cached = _devToken;
    if (!forceRefresh && cached != null && cached.expiresAt.difference(DateTime.now().toUtc()) > const Duration(days: 2)) {
      return cached;
    }
    return _devToken = await _transport.developerToken();
  }

  Future<void> _pushTokensToNative() async {
    final dev = await _developerToken();
    final user = _userToken;
    if (user == null) return;
    try {
      await _native.setTokens(developerToken: dev.token, musicUserToken: user);
    } on AppleMusicException catch (e) {
      // Browsing still works without the native SDK; playback will report it.
      if (e.kind != AppleMusicErrorKind.unsupported) rethrow;
    }
  }

  /// Confirms Apple accepts the token and learns the user's storefront.
  Future<void> _validate() async {
    final r = await _transport.call('me.storefront', const {}, musicUserToken: _userToken);
    final data = asJsonList(asJson(r.body)['data']);
    final sf = data.isEmpty ? null : readString(data.first, 'id');
    if (sf != null && RegExp(r'^[a-z]{2}$').hasMatch(sf)) _storefront = sf;
  }
}
