import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../shared/account_card.dart';
import '../shared/notifications_view.dart';
import 'reservations_view.dart';
import 'search_view.dart';

class StudentHome extends StatelessWidget {
  const StudentHome({super.key});

  @override
  Widget build(BuildContext context) => RoleShell(tabs: [
        ShellTab('StudyMate', 'Home', Icons.home_outlined, (goTo) => StudentDashboard(goTo: goTo)),
        ShellTab('Find a session', 'Search', Icons.search, (_) => const SearchView()),
        ShellTab('My reservations', 'Bookings', Icons.event_note_outlined, (_) => const ReservationsView()),
        ShellTab('Notifications', 'Alerts', Icons.notifications_outlined, (_) => const NotificationsView()),
        ShellTab('Profile', 'Profile', Icons.person_outline, (_) => const StudentProfile()),
      ]);
}

class StudentDashboard extends StatelessWidget {
  const StudentDashboard({super.key, required this.goTo});
  final void Function(int) goTo;

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return AsyncView<List<Reservation>>(
      load: () => auth.api.reservations(),
      header: [
        Greeting(name: auth.user?.firstName ?? '', subtitle: 'Find a peer tutor and book your seat.'),
        FilledButton.icon(onPressed: () => goTo(1), icon: const Icon(Icons.search), label: const Text('Find a session')),
        const SizedBox(height: 16),
      ],
      builder: (context, list, _) => [
        TileGrid([
          StatTile(label: 'Upcoming', value: '${list.length}', icon: Icons.event_available),
          StatTile(
            label: 'Subjects booked',
            value: '${list.map((r) => r.slot.subjectId).toSet().length}',
            icon: Icons.menu_book,
            color: AppColors.teal,
          ),
        ]),
        const SectionTitle('Next sessions'),
        if (list.isEmpty)
          const StateMessage(icon: Icons.event_busy, text: 'No upcoming sessions. Search for one!')
        else
          for (final r in list.take(3)) SlotCard(r.slot, status: r.status, onTap: () => goTo(2)),
      ],
    );
  }
}

class StudentProfile extends StatelessWidget {
  const StudentProfile({super.key});

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(padding: EdgeInsets.all(16), child: AccountCard());
}
