import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import 'reminder_service.dart';
import 'session_store.dart';
import 'studymate_api.dart';

const _taskName = 'studymate.reminderSync';

/// Runs about every 15 minutes, even with the app closed, so a tutor also gets a
/// reminder for a booking made while the app was not open.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final session = await const SessionStore().read();
      if (session == null || session.isExpired || !AppConfig.isConfigured) return true;
      final client = ApiClient()..token = session.token;
      await ReminderService.instance.sync(await StudyMateApi(client).reminders());
      return true;
    } catch (_) {
      return false; // Android retries later
    }
  });
}

class BackgroundSync {
  static Future<void> start() async {
    await Workmanager().initialize(backgroundDispatcher);
    await Workmanager().registerPeriodicTask(
      _taskName,
      _taskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> stop() => Workmanager().cancelAll();
}
