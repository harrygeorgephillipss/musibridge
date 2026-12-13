import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mochy-side playback preferences for Apple Music. Each one changes behaviour
/// Mochy controls itself; Apple-controlled audio settings are not represented
/// here because the Android MusicKit SDK exposes none (see docs/LIMITATIONS.md).
class AudioSettings extends ChangeNotifier {
  AudioSettings._(this._prefs);

  static const _kCellular = 'mochy.apple_music.allow_cellular_streaming';
  static const _kDataSaver = 'mochy.apple_music.data_saver_artwork';

  final SharedPreferencesAsync _prefs;
  bool _allowCellular = true;
  bool _dataSaver = false;

  static Future<AudioSettings> load({SharedPreferencesAsync? prefs}) async {
    final s = AudioSettings._(prefs ?? SharedPreferencesAsync());
    s._allowCellular = await s._prefs.getBool(_kCellular) ?? true;
    s._dataSaver = await s._prefs.getBool(_kDataSaver) ?? false;
    return s;
  }

  /// When false, Mochy refuses to start Apple Music playback on a metered
  /// (mobile data) connection. Enforced in AppleMusicProvider before every start.
  bool get allowCellularStreaming => _allowCellular;

  /// When true, artwork is requested at lower resolution to save data.
  bool get dataSaverArtwork => _dataSaver;

  Future<void> setAllowCellularStreaming(bool v) async {
    _allowCellular = v;
    notifyListeners();
    await _prefs.setBool(_kCellular, v);
  }

  Future<void> setDataSaverArtwork(bool v) async {
    _dataSaver = v;
    notifyListeners();
    await _prefs.setBool(_kDataSaver, v);
  }

  /// Artwork pixel size after applying data saver.
  int artworkPx(int requested) => _dataSaver ? (requested * 0.5).round().clamp(64, 600) : requested.clamp(64, 3000);
}
