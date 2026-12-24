import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';

/// What to do with one reminder. Pure logic, so it can be unit tested.
enum ReminderAction { schedule, showNow, nothing }

ReminderAction decideReminder({
  required DateTime startsAt,
  required DateTime now,
  required bool alreadyHandled,
}) {
  if (!startsAt.isAfter(now)) return ReminderAction.nothing;
  if (reminderTime(startsAt).isAfter(now)) return ReminderAction.schedule;
  // Booked (or first synced) less than an hour before the session.
  return alreadyHandled ? ReminderAction.nothing : ReminderAction.showNow;
}

DateTime reminderTime(DateTime startsAt) => startsAt.subtract(const Duration(hours: 1));

/// One key per (session, start time): a moved session gets a new reminder.
String reminderKey(Reminder r) => '${r.slotId}@${r.startsAt.toUtc().toIso8601String()}';

/// Schedules the local "session in 1 hour" notifications.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const _handledKey = 'handled_reminders';
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'session_reminders',
      'Session reminders',
      channelDescription: 'Sent one hour before a tutoring session',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<void> init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_studymate')),
    );
    _ready = true;
  }

  Future<void> requestPermission() async {
    await init();
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Makes the phone's scheduled reminders match the server's list.
  /// Safe to call repeatedly: the slot id is the notification id, so nothing is duplicated.
  Future<void> sync(List<Reminder> reminders) async {
    await init();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // the background task may have changed it
    final handled = (prefs.getStringList(_handledKey) ?? const <String>[]).toSet();

    // Drop reminders for sessions that were cancelled.
    final wanted = {for (final r in reminders) r.slotId};
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (!wanted.contains(pending.id)) await _plugin.cancel(id: pending.id);
    }

    final now = DateTime.now();
    final stillHandled = <String>[];
    for (final r in reminders) {
      final key = reminderKey(r);
      final action = decideReminder(startsAt: r.startsAt, now: now, alreadyHandled: handled.contains(key));
      switch (action) {
        case ReminderAction.schedule:
          await _schedule(r);
          stillHandled.add(key);
        case ReminderAction.showNow:
          await _plugin.show(id: r.slotId, title: 'Session starting soon', body: r.message, notificationDetails: _details);
          stillHandled.add(key);
        case ReminderAction.nothing:
          if (handled.contains(key)) stillHandled.add(key);
      }
    }
    await prefs.setStringList(_handledKey, stillHandled);
  }

  Future<void> _schedule(Reminder r) async {
    final when = tz.TZDateTime.from(reminderTime(r.startsAt).toUtc(), tz.UTC);
    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id: r.slotId,
          title: r.title,
          body: r.message,
          scheduledDate: when,
          notificationDetails: _details,
          androidScheduleMode: mode,
        );
    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      // Exact alarms were refused by the user: fall back to an approximate one.
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_handledKey);
  }
}
