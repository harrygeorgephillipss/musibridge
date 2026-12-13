import 'dart:async';

import 'package:flutter/services.dart';

import '../data/errors.dart';

/// Dart side of the Kotlin MusicKit bridge (see android/…/MochyAppleMusicPlugin.kt).
///
/// Channel protocol (kept in sync with `Protocol.kt`):
///  methods  `app.mochy/apple_music`
///  events   `app.mochy/apple_music/events` → `{event: 'state' | 'error', …}`
class AppleMusicNative {
  AppleMusicNative({MethodChannel? methods, EventChannel? events})
      : _methods = methods ?? const MethodChannel('app.mochy/apple_music'),
        _events = events ?? const EventChannel('app.mochy/apple_music/events');

  final MethodChannel _methods;
  final EventChannel _events;
  Stream<Map<String, Object?>>? _stream;

  /// Native playback state and errors, broadcast.
  Stream<Map<String, Object?>> get events => _stream ??= _events
      .receiveBroadcastStream()
      .map((e) => (e as Map).map((k, v) => MapEntry(k.toString(), v)))
      .asBroadcastStream();

  Future<NativeCapabilities> capabilities() async =>
      NativeCapabilities.from(await _invoke<Map<Object?, Object?>>('getCapabilities') ?? const {});

  /// Runs Apple's MusicKit authorization flow (Apple Music app / Apple sign-in UI).
  /// Returns the Music User Token. Mochy never sees the Apple ID password.
  Future<String> authorize(String developerToken, {String? startScreenMessage}) async {
    final token = await _invoke<String>('authorize', {
      'developerToken': developerToken,
      'startScreenMessage': ?startScreenMessage,
    });
    if (token == null || token.isEmpty) {
      throw const AppleMusicException(AppleMusicErrorKind.unknown, 'Apple Music did not return an authorization.');
    }
    return token;
  }

  Future<void> setTokens({required String developerToken, required String musicUserToken}) =>
      _invoke<void>('setTokens', {'developerToken': developerToken, 'musicUserToken': musicUserToken});

  Future<void> clearTokens() => _invoke<void>('clearTokens');

  Future<void> playSongs(
    List<String> catalogIds, {
    int startIndex = 0,
    int? startPositionMs,
    bool shuffle = false,
    bool playWhenReady = true,
  }) =>
      _invoke<void>('playSongs', {
        'ids': catalogIds,
        'startIndex': startIndex,
        'startPositionMs': ?startPositionMs,
        'shuffle': shuffle,
        'playWhenReady': playWhenReady,
      });

  Future<void> playStation(String stationId) => _invoke<void>('playStation', {'id': stationId});

  Future<void> play() => _invoke<void>('play');
  Future<void> pause() => _invoke<void>('pause');
  Future<void> stop() => _invoke<void>('stop');
  Future<void> next() => _invoke<void>('next');
  Future<void> previous() => _invoke<void>('previous');
  Future<void> seekTo(int positionMs) => _invoke<void>('seekTo', {'positionMs': positionMs});
  Future<void> setShuffle(bool enabled) => _invoke<void>('setShuffle', {'enabled': enabled});
  Future<void> setRepeat(String mode) => _invoke<void>('setRepeat', {'mode': mode});

  /// Inserts songs after the current item / at the end of the native queue.
  /// Only available when [NativeCapabilities.queueInsertion] is true.
  Future<void> insertSongs(List<String> catalogIds, {required bool afterCurrent}) =>
      _invoke<void>('insertSongs', {'ids': catalogIds, 'afterCurrent': afterCurrent});

  /// Jumps to, removes or moves items of Apple's queue by position.
  /// Only available when [NativeCapabilities.queueEditing] is true.
  Future<void> skipToIndex(int index) => _invoke<void>('skipToIndex', {'index': index});
  Future<void> removeAt(int index) => _invoke<void>('removeAt', {'index': index});
  Future<void> moveItem(int from, int to) => _invoke<void>('moveItem', {'from': from, 'to': to});

  Future<Map<String, Object?>> state() async =>
      (await _invoke<Map<Object?, Object?>>('getState') ?? const {}).map((k, v) => MapEntry(k.toString(), v));

  Future<AudioOutputInfo> audioOutput() async =>
      AudioOutputInfo.from(await _invoke<Map<Object?, Object?>>('getAudioOutput') ?? const {});

  /// Opens the Apple Music app (or its Google Play listing if not installed).
  Future<void> openAppleMusicApp() => _invoke<void>('openAppleMusicApp');

  Future<bool> isActiveNetworkMetered() async => await _invoke<bool>('isActiveNetworkMetered') ?? false;

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw mapNativeError(e.code, e.message);
    } on MissingPluginException {
      throw const AppleMusicException(AppleMusicErrorKind.unsupported, 'Apple Music playback is only available on Android.');
    }
  }
}

/// Error codes produced by the Kotlin side (Protocol.kt → ErrorCodes).
AppleMusicException mapNativeError(String code, String? message) {
  switch (code) {
    case 'USER_CANCELLED':
      return AppleMusicException(AppleMusicErrorKind.cancelled, 'Apple Music sign-in was cancelled.', detail: code);
    case 'NO_SUBSCRIPTION':
      return AppleMusicException(AppleMusicErrorKind.subscriptionRequired,
          'This Apple Account doesn’t have an Apple Music subscription.', detail: code);
    case 'SUBSCRIPTION_EXPIRED':
      return AppleMusicException(AppleMusicErrorKind.subscriptionRequired, 'Your Apple Music subscription has expired.', detail: code);
    case 'TOKEN_FETCH_ERROR':
      return AppleMusicException(AppleMusicErrorKind.serviceMisconfigured,
          'Apple couldn’t authorize Mochy right now. Try again later.', detail: code);
    case 'SDK_UNAVAILABLE':
      return AppleMusicException(AppleMusicErrorKind.unsupported,
          'This build of Mochy doesn’t include Apple’s MusicKit SDK.', detail: code);
    case 'NOT_AUTHORIZED':
      return AppleMusicException(AppleMusicErrorKind.authorizationRequired, 'Connect Apple Music to play songs.', detail: code);
    case 'UNSUPPORTED':
      return AppleMusicException(AppleMusicErrorKind.unsupported, message ?? 'Not supported by Apple’s Android SDK.', detail: code);
    case 'NO_ACTIVITY':
    case 'BUSY':
      return AppleMusicException(AppleMusicErrorKind.unknown, message ?? 'Try again.', detail: code);
    case 'PLAYBACK_ERROR':
      return AppleMusicException(AppleMusicErrorKind.unknown, message ?? 'Apple Music couldn’t play this item.', detail: code);
    default:
      return AppleMusicException(AppleMusicErrorKind.unknown, message ?? 'Apple Music error.', detail: code);
  }
}

class NativeCapabilities {
  const NativeCapabilities({
    required this.sdkAvailable,
    required this.queueInsertion,
    required this.stationPlayback,
    this.queueEditing = false,
    this.appleMusicAppInstalled,
  });

  /// Apple's MusicKit AARs were bundled into this build.
  final bool sdkAvailable;

  /// Apple's controller accepts `addQueueItems` (it reports
  /// `canAppendToPlaybackQueue`/`canPrependToPlaybackQueue` and the method links).
  final bool queueInsertion;

  /// Apple's controller can jump to, remove and move queue items by queue id
  /// (it reports `canEditPlaybackQueue` and the methods link).
  final bool queueEditing;

  /// Apple's Android SDK has no station media item type, so this is false
  /// unless a future SDK adds one and the native layer is updated for it.
  final bool stationPlayback;

  /// Whether the Apple Music Android app is installed (its sign-in flow uses it).
  final bool? appleMusicAppInstalled;

  static NativeCapabilities from(Map<Object?, Object?> m) => NativeCapabilities(
        sdkAvailable: m['sdkAvailable'] == true,
        queueInsertion: m['queueInsertion'] == true,
        stationPlayback: m['stationPlayback'] == true,
        queueEditing: m['queueEditing'] == true,
        appleMusicAppInstalled: m['appleMusicAppInstalled'] as bool?,
      );
}

/// Audio output facts read from Android's AudioManager. Every field is what the
/// OS reports; nothing is inferred about the stream Apple's SDK is decoding.
class AudioOutputInfo {
  const AudioOutputInfo({required this.devices, this.outputSampleRate, this.outputFramesPerBuffer});

  final List<AudioOutputDevice> devices;

  /// `AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE` — the device's native mixer rate.
  final int? outputSampleRate;
  final int? outputFramesPerBuffer;

  static AudioOutputInfo from(Map<Object?, Object?> m) => AudioOutputInfo(
        devices: [
          for (final d in (m['devices'] as List?) ?? const [])
            if (d is Map) AudioOutputDevice.from(d),
        ],
        outputSampleRate: (m['outputSampleRate'] as num?)?.toInt(),
        outputFramesPerBuffer: (m['outputFramesPerBuffer'] as num?)?.toInt(),
      );
}

class AudioOutputDevice {
  const AudioOutputDevice({
    required this.kind,
    required this.name,
    this.sampleRates = const [],
    this.channelCounts = const [],
    this.encodings = const [],
  });

  /// `speaker`, `wired`, `usb`, `bluetooth_a2dp`, `bluetooth_le`, `hdmi`, `other`.
  final String kind;
  final String name;
  final List<int> sampleRates;
  final List<int> channelCounts;
  final List<String> encodings;

  bool get isExternalDac => kind == 'usb';
  bool get isBluetooth => kind.startsWith('bluetooth');

  static AudioOutputDevice from(Map<Object?, Object?> m) => AudioOutputDevice(
        kind: m['kind']?.toString() ?? 'other',
        name: m['name']?.toString() ?? '',
        sampleRates: [for (final r in (m['sampleRates'] as List?) ?? const []) if (r is num) r.toInt()],
        channelCounts: [for (final r in (m['channelCounts'] as List?) ?? const []) if (r is num) r.toInt()],
        encodings: [for (final r in (m['encodings'] as List?) ?? const []) r.toString()],
      );
}
