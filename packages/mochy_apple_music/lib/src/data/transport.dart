import 'package:cloud_functions/cloud_functions.dart';

import 'errors.dart';

/// Raw response from the Apple Music proxy.
class AppleApiResponse {
  const AppleApiResponse({required this.status, required this.body, this.nextOffset, this.cached = false});

  final int status;
  final Object? body;
  final int? nextOffset;
  final bool cached;
}

class DeveloperTokenResponse {
  const DeveloperTokenResponse(this.token, this.expiresAt);

  final String token;

  /// When Apple will stop accepting this token.
  final DateTime expiresAt;
}

/// How the module reaches Apple Music. Production uses [CloudFunctionsTransport];
/// tests substitute recorded responses.
abstract interface class AppleMusicTransport {
  Future<AppleApiResponse> call(String op, Map<String, Object?> params, {String? musicUserToken});

  Future<DeveloperTokenResponse> developerToken();
}

/// Calls the `appleMusicApi` / `appleMusicDeveloperToken` callable functions.
/// Firebase Auth and App Check tokens are attached automatically by the
/// cloud_functions plugin when Mochy has initialised those products.
class CloudFunctionsTransport implements AppleMusicTransport {
  CloudFunctionsTransport({FirebaseFunctions? functions, String region = 'asia-south1'})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: region);

  final FirebaseFunctions _functions;

  @override
  Future<AppleApiResponse> call(String op, Map<String, Object?> params, {String? musicUserToken}) async {
    try {
      final result = await _functions
          .httpsCallable('appleMusicApi', options: HttpsCallableOptions(timeout: const Duration(seconds: 25)))
          .call<Object?>({
        'op': op,
        'params': params,
        'musicUserToken': ?musicUserToken,
      });
      final data = result.data;
      if (data is! Map) throw const AppleMusicException(AppleMusicErrorKind.unknown, 'Unexpected response from Mochy.');
      return AppleApiResponse(
        status: (data['status'] as num?)?.toInt() ?? 200,
        body: data['body'],
        nextOffset: (data['nextOffset'] as num?)?.toInt(),
        cached: data['cached'] == true,
      );
    } on FirebaseFunctionsException catch (e) {
      throw mapFunctionsError(e.code, e.message, e.details);
    }
  }

  @override
  Future<DeveloperTokenResponse> developerToken() async {
    try {
      final result = await _functions.httpsCallable('appleMusicDeveloperToken').call<Object?>();
      final data = result.data;
      if (data is! Map || data['token'] is! String || data['expiresAt'] is! num) {
        throw const AppleMusicException(AppleMusicErrorKind.serviceMisconfigured, 'Mochy could not get an Apple Music token.');
      }
      return DeveloperTokenResponse(
        data['token'] as String,
        DateTime.fromMillisecondsSinceEpoch((data['expiresAt'] as num).toInt() * 1000, isUtc: true),
      );
    } on FirebaseFunctionsException catch (e) {
      throw mapFunctionsError(e.code, e.message, e.details);
    }
  }
}

/// Maps the server's HttpsError codes + `details.reason` into [AppleMusicException].
AppleMusicException mapFunctionsError(String code, String? message, Object? details) {
  final reason = details is Map ? details['reason']?.toString() : null;
  final msg = message ?? 'Something went wrong.';
  switch (reason) {
    case 'music_user_token_invalid':
      return AppleMusicException(AppleMusicErrorKind.authorizationRequired,
          'Your Apple Music connection has expired or was revoked. Reconnect to continue.', detail: reason);
    case 'developer_token_rejected':
    case 'server_credentials_missing':
      return AppleMusicException(AppleMusicErrorKind.serviceMisconfigured,
          'Apple Music is not available in Mochy right now.', detail: reason);
    case 'firebase_auth_required':
      return AppleMusicException(AppleMusicErrorKind.mochySignInRequired, 'Sign in to Mochy to use Apple Music.', detail: reason);
    case 'rate_limited':
    case 'mochy_rate_limited':
      return AppleMusicException(AppleMusicErrorKind.rateLimited, msg, detail: reason);
    case 'not_found':
      return AppleMusicException(AppleMusicErrorKind.notFound, 'This item isn’t available in your country or region.', detail: reason);
  }
  switch (code) {
    case 'unauthenticated':
      // Missing Firebase Auth or a failed App Check attestation.
      return AppleMusicException(AppleMusicErrorKind.mochySignInRequired,
          'Mochy couldn’t verify your session. Sign in again or update the app.', detail: code);
    case 'unavailable':
    case 'deadline-exceeded':
      return AppleMusicException(AppleMusicErrorKind.network, 'Can’t reach Apple Music. Check your connection.', detail: code);
    case 'resource-exhausted':
      return AppleMusicException(AppleMusicErrorKind.rateLimited, msg, detail: code);
    case 'not-found':
      return AppleMusicException(AppleMusicErrorKind.notFound, msg, detail: code);
    case 'permission-denied':
      return AppleMusicException(AppleMusicErrorKind.authorizationRequired, msg, detail: code);
    default:
      return AppleMusicException(AppleMusicErrorKind.unknown, msg, detail: code);
  }
}
