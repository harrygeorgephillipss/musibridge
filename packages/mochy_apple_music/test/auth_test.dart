import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochy_apple_music/mochy_apple_music.dart';

import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.mochy/apple_music');
  final calls = <MethodCall>[];
  late Object? Function(MethodCall) nativeHandler;

  setUp(() {
    calls.clear();
    nativeHandler = (_) => null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return nativeHandler(c);
    });
  });

  FakeTransport transport({bool tokenValid = true}) => FakeTransport({
        'me.storefront': (_, token) => tokenValid
            ? {
                'data': [
                  {'id': 'in', 'type': 'storefronts'},
                ],
              }
            : const AppleMusicException(AppleMusicErrorKind.authorizationRequired, 'expired'),
      });

  test('connect runs MusicKit authorization, validates and stores the token', () async {
    nativeHandler = (c) => c.method == 'authorize' ? 'user-token' : null;
    final store = MemoryTokenStore();
    final t = transport();
    final auth = AppleMusicAuthController(transport: t, native: AppleMusicNative(), tokenStore: store, fallbackStorefront: 'us');
    await auth.initialize();
    expect(auth.connection, AppleMusicConnection.disconnected);

    await auth.connect();
    expect(auth.connection, AppleMusicConnection.connected);
    expect(auth.subscription, AppleSubscriptionState.active);
    expect(auth.storefront, 'in');
    expect(store.value, 'user-token');
    expect(await auth.musicUserToken(), 'user-token');
    final authorize = calls.firstWhere((c) => c.method == 'authorize');
    expect((authorize.arguments as Map)['developerToken'], startsWith('dev-token'));
    final setTokens = calls.firstWhere((c) => c.method == 'setTokens');
    expect((setTokens.arguments as Map)['musicUserToken'], 'user-token');
  });

  test('cancelling sign-in leaves Mochy disconnected without an error', () async {
    nativeHandler = (c) => c.method == 'authorize' ? throw PlatformException(code: 'USER_CANCELLED') : null;
    final auth = AppleMusicAuthController(transport: transport(), native: AppleMusicNative(), tokenStore: MemoryTokenStore());
    await auth.initialize();
    await auth.connect();
    expect(auth.connection, AppleMusicConnection.disconnected);
    expect(auth.lastError, isNull);
  });

  test('no subscription is reported as such', () async {
    nativeHandler = (c) => c.method == 'authorize' ? throw PlatformException(code: 'NO_SUBSCRIPTION') : null;
    final store = MemoryTokenStore();
    final auth = AppleMusicAuthController(transport: transport(), native: AppleMusicNative(), tokenStore: store);
    await auth.initialize();
    await expectLater(auth.connect(), throwsA(isA<AppleMusicException>().having((e) => e.kind, 'kind', AppleMusicErrorKind.subscriptionRequired)));
    expect(auth.subscription, AppleSubscriptionState.noSubscription);
    expect(store.value, isNull);
  });

  test('an expired stored token asks the user to reconnect', () async {
    final auth = AppleMusicAuthController(
      transport: transport(tokenValid: false),
      native: AppleMusicNative(),
      tokenStore: MemoryTokenStore('old'),
    );
    await auth.initialize();
    expect(auth.connection, AppleMusicConnection.reconnectRequired);
    expect(await auth.musicUserToken(), isNull);
    expect(() => auth.ensureAuthorized(), throwsA(isA<AppleMusicException>()));
  });

  test('offline at launch keeps the saved authorization', () async {
    final t = FakeTransport({'me.storefront': (_, _) => const AppleMusicException(AppleMusicErrorKind.network, 'offline')});
    final auth = AppleMusicAuthController(transport: t, native: AppleMusicNative(), tokenStore: MemoryTokenStore('saved'));
    await auth.initialize();
    expect(auth.connection, AppleMusicConnection.connected);
  });

  test('a token rejected mid-session flips to reconnectRequired', () async {
    final auth = AppleMusicAuthController(transport: transport(), native: AppleMusicNative(), tokenStore: MemoryTokenStore('saved'));
    await auth.initialize();
    auth.onAuthorizationRejected();
    expect(auth.connection, AppleMusicConnection.reconnectRequired);
  });

  test('disconnect deletes the token and clears native state', () async {
    final store = MemoryTokenStore('saved');
    var stopped = false;
    final auth = AppleMusicAuthController(transport: transport(), native: AppleMusicNative(), tokenStore: store)
      ..onDisconnected = () => stopped = true;
    await auth.initialize();
    await auth.disconnect();
    expect(store.value, isNull);
    expect(stopped, isTrue);
    expect(calls.map((c) => c.method), contains('clearTokens'));
    expect(auth.connection, AppleMusicConnection.disconnected);
  });

  test('developer token is refreshed before it expires', () async {
    final t = transport()..devTokenExpiry = DateTime.now().toUtc().add(const Duration(hours: 20));
    final auth = AppleMusicAuthController(transport: t, native: AppleMusicNative(), tokenStore: MemoryTokenStore('saved'));
    await auth.initialize();
    final before = t.devTokenCalls;
    await auth.ensureAuthorized();
    expect(t.devTokenCalls, before + 1);
  });

  test('server errors map to user-facing kinds', () {
    expect(mapFunctionsError('permission-denied', 'x', {'reason': 'music_user_token_invalid'}).kind, AppleMusicErrorKind.authorizationRequired);
    expect(mapFunctionsError('failed-precondition', 'x', {'reason': 'server_credentials_missing'}).kind, AppleMusicErrorKind.serviceMisconfigured);
    expect(mapFunctionsError('unavailable', null, null).kind, AppleMusicErrorKind.network);
    expect(mapFunctionsError('unauthenticated', null, null).kind, AppleMusicErrorKind.mochySignInRequired);
  });
}
