/// Errors surfaced by the Apple Music module, already classified for the UI.
library;

enum AppleMusicErrorKind {
  /// The user has not connected Apple Music, or Apple rejected/revoked their token.
  authorizationRequired,

  /// Apple's auth flow reported no active Apple Music subscription.
  subscriptionRequired,

  /// The user cancelled Apple's sign-in.
  cancelled,

  /// Mochy's Firebase session is missing (user signed out of Mochy).
  mochySignInRequired,

  /// Server credentials are missing or Apple rejected the developer token.
  serviceMisconfigured,

  /// Network failure or Apple / Firebase temporarily unavailable.
  network,

  /// Too many requests.
  rateLimited,

  notFound,

  /// The device / Apple SDK cannot do what was asked (e.g. SDK not bundled,
  /// Apple Music app missing, unsupported queue operation).
  unsupported,

  /// Playback blocked by Mochy's "stream over mobile data" setting.
  cellularBlocked,

  unknown,
}

class AppleMusicException implements Exception {
  const AppleMusicException(this.kind, this.message, {this.detail});

  final AppleMusicErrorKind kind;

  /// Human-readable, safe to show. Never contains tokens.
  final String message;

  /// Machine-readable reason from the server or native layer.
  final String? detail;

  bool get needsReconnect => kind == AppleMusicErrorKind.authorizationRequired;

  @override
  String toString() => 'AppleMusicException(${kind.name}: $message${detail == null ? '' : ' [$detail]'})';
}
