import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class BookedSessionsView extends StatelessWidget {
  const BookedSessionsView({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return AsyncView<List<Slot>>(
      load: () async {
        final sessions = await auth.api.bookedSessions();
        await auth.syncReminders();
        return sessions;
      },
      isEmpty: (d) => d.isEmpty,
      emptyText: 'No students have booked your sessions yet.',
      emptyIcon: Icons.groups_outlined,
      builder: (context, sessions, _) {
        final upcoming = sessions.where((s) => s.state != 'completed').toList().reversed;
        final past = sessions.where((s) => s.state == 'completed');
        Widget card(Slot s) => SlotCard(s, status: s.state, extra: [
              const Divider(),
              const Text('Registered students', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final student in s.students) IconLine(Icons.person, '${student.fullName} (${student.email})'),
            ]);
        return [
          if (upcoming.isNotEmpty) const SectionTitle('Upcoming'),
          for (final s in upcoming) card(s),
          if (past.isNotEmpty) const SectionTitle('Past'),
          for (final s in past) card(s),
        ];
      },
    );
  }
}
