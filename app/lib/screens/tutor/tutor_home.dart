import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../shared/notifications_view.dart';
import 'booked_sessions_view.dart';
import 'my_slots_view.dart';
import 'profile_view.dart';

class TutorHome extends StatelessWidget {
  const TutorHome({super.key});

  @override
  Widget build(BuildContext context) => RoleShell(tabs: [
        ShellTab('Tutor dashboard', 'Home', Icons.dashboard_outlined, (goTo) => TutorDashboard(goTo: goTo)),
        ShellTab('My availability', 'Slots', Icons.calendar_month_outlined, (_) => const MySlotsView()),
        ShellTab('Booked sessions', 'Booked', Icons.groups_outlined, (_) => const BookedSessionsView()),
        ShellTab('Notifications', 'Alerts', Icons.notifications_outlined, (_) => const NotificationsView()),
        ShellTab('Tutor profile', 'Profile', Icons.person_outline, (_) => const TutorProfileView()),
      ]);
}

class TutorDashboard extends StatelessWidget {
  const TutorDashboard({super.key, required this.goTo});
  final void Function(int) goTo;

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return AsyncView<(List<Slot>, List<Slot>)>(
      load: () async => (await auth.api.mySlots(), await auth.api.bookedSessions()),
      header: [Greeting(name: auth.user?.firstName ?? '', subtitle: 'Thank you for helping your peers.')],
      builder: (context, data, _) {
        final (slots, sessions) = data;
        final upcoming = sessions.where((s) => s.state != 'completed').toList().reversed.toList();
        final completed = sessions.where((s) => s.state == 'completed').length;
        return [
          TileGrid([
            StatTile(label: 'Open slots', value: '${slots.length}', icon: Icons.calendar_month),
            StatTile(label: 'Booked upcoming', value: '${upcoming.length}', icon: Icons.groups, color: AppColors.teal),
            StatTile(label: 'Completed', value: '$completed', icon: Icons.task_alt, color: AppColors.warning),
            StatTile(
              label: 'Students waiting',
              value: '${upcoming.fold(0, (sum, s) => sum + s.booked)}',
              icon: Icons.school,
            ),
          ]),
          FilledButton.icon(onPressed: () => goTo(1), icon: const Icon(Icons.add), label: const Text('Manage availability')),
          const SizedBox(height: 12),
          const SectionTitle('Next booked sessions'),
          if (upcoming.isEmpty)
            const StateMessage(icon: Icons.event_busy, text: 'No student has booked an upcoming session yet.')
          else
            for (final s in upcoming.take(3)) SlotCard(s, status: s.state, onTap: () => goTo(2)),
        ];
      },
    );
  }
}
