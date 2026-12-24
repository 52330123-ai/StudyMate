import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/async_view.dart';

/// Booking messages and due reminders (students and tutors).
class NotificationsView extends StatelessWidget {
  const NotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return AsyncView<List<Notice>>(
      load: () async {
        final notices = await auth.api.notifications();
        await auth.syncReminders();
        if (notices.any((n) => !n.read)) await auth.api.markNotificationsRead();
        return notices;
      },
      isEmpty: (d) => d.isEmpty,
      emptyText: 'No notifications yet.\nReminders appear here one hour before a session.',
      emptyIcon: Icons.notifications_none,
      builder: (context, notices, _) => [
        for (final n in notices)
          Card(
            child: ListTile(
              leading: Icon(
                switch (n.type) {
                  'reminder' => Icons.alarm,
                  'cancellation' => Icons.event_busy,
                  _ => Icons.event_available,
                },
                color: n.type == 'cancellation' ? AppColors.danger : AppColors.indigo,
              ),
              title: Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.w500 : FontWeight.w800)),
              subtitle: Text('${n.message}\n${timeAgo(n.time)}'),
              isThreeLine: true,
            ),
          ),
      ],
    );
  }
}
