import 'dart:convert';

import 'package:anythink_client/anythink_client.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the session in the Keychain on iOS and encrypted storage on Android.
class SecureSessionStore implements SessionStore {
  const SecureSessionStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'anythink_session';

  final FlutterSecureStorage _storage;

  @override
  Future<AnythinkSession?> read() async {
    final value = await _storage.read(key: _key);
    if (value == null) return null;
    try {
      return AnythinkSession.fromJson(
        jsonDecode(value) as Map<String, Object?>,
      );
    } on Object {
      // Written by an incompatible version. Signing in again is the way out.
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(AnythinkSession session) =>
      _storage.write(key: _key, value: jsonEncode(session.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
