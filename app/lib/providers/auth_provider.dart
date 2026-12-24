import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/models.dart';
import '../services/background_sync.dart';
import '../services/reminder_service.dart';
import '../services/session_store.dart';
import '../services/studymate_api.dart';

/// Holds the signed-in user and the 24-hour session.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this.api, {this._store = const SessionStore(), this.remindersEnabled = true}) {
    api.client.onSessionExpired = (message) => _endSession(message: message);
  }

  final StudyMateApi api;
  final SessionStore _store;
  final bool remindersEnabled; // switched off in widget tests

  bool loading = true;
  AppUser? user;
  String? notice; // shown once on the login screen
  Timer? _expiryTimer;

  Future<void> restore() async {
    final saved = await _store.read();
    if (saved != null) {
      if (saved.isExpired) {
        await _endSession(message: 'Your 24-hour session has ended. Please sign in again.');
      } else {
        _begin(saved);
        try {
          user = await api.me();
        } on ApiException catch (_) {
          // Offline: keep the saved session. A 401 is handled by onSessionExpired.
        }
      }
    }
    loading = false;
    notifyListeners();
    unawaited(_startReminders());
  }

  Future<void> login(Json form) async {
    final data = await api.login(form);
    final session = StoredSession(
      data['token'] as String,
      DateTime.parse(data['expires_at'] as String),
      AppUser.fromJson(data['user'] as Json),
    );
    await _store.save(session);
    notice = null;
    _begin(session);
    notifyListeners();
    unawaited(_startReminders());
  }

  void _begin(StoredSession session) {
    api.client.token = session.token;
    user = session.user;
    _expiryTimer?.cancel();
    _expiryTimer = Timer(session.expiresAt.difference(DateTime.now()), checkExpiry);
  }

  /// Also called when the app returns to the foreground (timers pause in the background).
  Future<void> checkExpiry() async {
    if (user == null) return;
    final saved = await _store.read();
    if (saved == null || saved.isExpired) {
      await _endSession(message: 'Your 24-hour session has ended. Please sign in again.');
    } else {
      await syncReminders();
    }
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } on ApiException catch (_) {
      // Signing out locally must work without a connection.
    }
    await _endSession(cancelReminders: true);
  }

  /// On expiry the already scheduled reminders stay (the reservations are still
  /// real); an explicit logout removes them.
  Future<void> _endSession({String? message, bool cancelReminders = false}) async {
    _expiryTimer?.cancel();
    api.client.token = null;
    user = null;
    notice = message;
    await _store.clear();
    if (remindersEnabled) {
      try {
        await BackgroundSync.stop();
        if (cancelReminders) await ReminderService.instance.cancelAll();
      } catch (e) {
        debugPrint('Reminder cleanup failed: $e');
      }
    }
    notifyListeners();
  }

  bool get _wantsReminders => remindersEnabled && user != null && user!.role != 'admin';

  Future<void> _startReminders() async {
    if (!_wantsReminders) return;
    try {
      await ReminderService.instance.requestPermission();
      await BackgroundSync.start();
    } catch (e) {
      debugPrint('Reminder setup failed: $e');
    }
    await syncReminders();
  }

  Future<void> syncReminders() async {
    if (!_wantsReminders) return;
    try {
      await ReminderService.instance.sync(await api.reminders());
    } catch (e) {
      debugPrint('Reminder sync failed: $e');
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }
}
