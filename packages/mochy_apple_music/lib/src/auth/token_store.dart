import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the Music User Token is kept on the device. It is never written to
/// Firestore, logs, or shared preferences.
abstract interface class MusicUserTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Android Keystore-backed storage via flutter_secure_storage.
class SecureMusicUserTokenStore implements MusicUserTokenStore {
  SecureMusicUserTokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'mochy.apple_music.music_user_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}
