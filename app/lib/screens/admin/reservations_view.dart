import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';
import 'filtered_list.dart';

/// Active reservations and reservation history.
class AdminReservationsView extends StatelessWidget {
  const AdminReservationsView({super.key});

  @override
  Widget build(BuildContext context) {
    Widget list(String status, String empty) => FilteredList<Reservation>(
          load: (query) => context.read<AuthProvider>().api.adminReservations({...query, 'status': status}),
          emptyText: empty,
          itemBuilder: (r) => SlotCard(r.slot, status: r.status, extra: [IconLine(Icons.school, 'Student: ${r.studentName}')]),
        );
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        const TabBar(tabs: [Tab(text: 'Active'), Tab(text: 'History')]),
        Expanded(
          child: TabBarView(children: [
            list('active', 'No active reservations match.'),
            list('history', 'No past reservations match.'),
          ]),
        ),
      ]),
    );
  }
}
