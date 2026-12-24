import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/models.dart';

class StoredSession {
  const StoredSession(this.token, this.expiresAt, this.user);

  final String token;
  final DateTime expiresAt;
  final AppUser user;

  bool get isExpired => !DateTime.now().isBefore(expiresAt);
}

/// Keeps the session token encrypted with the Android Keystore.
class SessionStore {
  const SessionStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'studymate_session';
  final FlutterSecureStorage _storage;

  Future<StoredSession?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Json;
      return StoredSession(
        json['token'] as String,
        DateTime.parse(json['expires_at'] as String),
        AppUser.fromJson(json['user'] as Json),
      );
    } catch (_) {
      await clear(); // unreadable data: start again from the login screen
      return null;
    }
  }

  Future<void> save(StoredSession session) => _storage.write(
        key: _key,
        value: jsonEncode({
          'token': session.token,
          'expires_at': session.expiresAt.toUtc().toIso8601String(),
          'user': session.user.toJson(),
        }),
      );

  Future<void> clear() => _storage.delete(key: _key);
}
