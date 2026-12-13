import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../data/errors.dart';
import '../../domain/models.dart';
import '../../playback/apple_tracks.dart';
import '../screens/connect_screen.dart';
import '../screens/audio_settings_screen.dart';
import 'states.dart';

/// Playback entry points used by every screen. They report failures in a way
/// the user can act on (connect, change setting) rather than failing silently.
class PlaybackActions {
  const PlaybackActions._();

  static Future<void> playTracks(BuildContext context, List<AppleTrack> tracks, {AppleTrack? start, bool shuffle = false}) async {
    final module = AppleMusicScope.of(context);
    final q = playableQueue(tracks, start);
    if (q.tracks.isEmpty) {
      showAmSnack(context, 'These songs can’t be played through Apple Music on Android.');
      return;
    }
    await guard(context, () => module.player.playQueue(q.tracks, startIndex: shuffle ? 0 : q.startIndex, shuffle: shuffle));
  }

  static Future<void> playNext(BuildContext context, List<AppleTrack> tracks) async {
    final module = AppleMusicScope.of(context);
    final q = playableQueue(tracks).tracks;
    if (q.isEmpty) return;
    final ok = await guard(context, () => module.player.insertNext(q));
    if (ok && context.mounted) showAmSnack(context, q.length == 1 ? 'Playing next' : '${q.length} songs playing next');
  }

  static Future<void> addToQueue(BuildContext context, List<AppleTrack> tracks) async {
    final module = AppleMusicScope.of(context);
    final q = playableQueue(tracks).tracks;
    if (q.isEmpty) return;
    final ok = await guard(context, () => module.player.append(q));
    if (ok && context.mounted) showAmSnack(context, 'Added to queue');
  }

  static Future<void> playStation(BuildContext context, AppleStation station) async {
    final module = AppleMusicScope.of(context);
    await guard(context, () async {
      if (!identical(module.player.activeProvider, module.provider)) await module.player.stop();
      await module.provider.playStation(station.id);
      await module.player.adoptIfPlaying(module.provider);
    });
  }

  /// Runs [action]; returns false (after telling the user why) if it failed.
  static Future<bool> guard(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on AppleMusicException catch (e) {
      if (!context.mounted) return false;
      switch (e.kind) {
        case AppleMusicErrorKind.authorizationRequired:
          await Navigator.of(context, rootNavigator: true).push(ConnectScreen.route());
        case AppleMusicErrorKind.cellularBlocked:
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(e.message),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () => Navigator.of(context, rootNavigator: true).push(AudioSettingsScreen.route()),
            ),
          ));
        default:
          showAmSnack(context, e.message);
      }
      return false;
    } catch (e) {
      if (context.mounted) showAmSnack(context, e.toString());
      return false;
    }
  }
}
