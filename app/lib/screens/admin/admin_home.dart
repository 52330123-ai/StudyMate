import 'package:flutter/material.dart';

import '../../widgets/common.dart';
import 'availability_view.dart';
import 'dashboard_view.dart';
import 'reservations_view.dart';
import 'top_helpers_view.dart';
import 'tutors_view.dart';

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) => RoleShell(tabs: [
        ShellTab('Admin dashboard', 'Home', Icons.dashboard_outlined, (_) => const AdminDashboard()),
        ShellTab('Peer tutor directory', 'Tutors', Icons.badge_outlined, (_) => const TutorsView()),
        ShellTab('Tutor availability', 'Slots', Icons.calendar_month_outlined, (_) => const AvailabilityView()),
        ShellTab('Reservations', 'Bookings', Icons.event_note_outlined, (_) => const AdminReservationsView()),
        ShellTab('Top helpers', 'Top', Icons.emoji_events_outlined, (_) => const TopHelpersView()),
      ]);
}
