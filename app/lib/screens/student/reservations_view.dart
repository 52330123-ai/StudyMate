import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class ReservationsView extends StatelessWidget {
  const ReservationsView({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: Column(children: [
          TabBar(tabs: [Tab(text: 'Upcoming'), Tab(text: 'History')]),
          Expanded(child: TabBarView(children: [_ReservationList(history: false), _ReservationList(history: true)])),
        ]),
      );
}

class _ReservationList extends StatelessWidget {
  const _ReservationList({required this.history});
  final bool history;

  Future<void> _cancel(BuildContext context, Reservation r, VoidCallback refresh) async {
    final auth = context.read<AuthProvider>();
    if (!await confirm(context, 'Cancel reservation?', 'Your seat will be offered to other students.', yes: 'Cancel it')) {
      return;
    }
    try {
      await auth.api.cancelReservation(r.id);
      await auth.syncReminders();
      if (context.mounted) showMessage(context, 'Reservation cancelled.');
    } catch (e) {
      if (context.mounted) showMessage(context, '$e', error: true);
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) => AsyncView<List<Reservation>>(
        load: () => context.read<AuthProvider>().api.reservations(history: history),
        isEmpty: (d) => d.isEmpty,
        emptyText: history ? 'No past reservations yet.' : 'You have no upcoming reservations.',
        builder: (context, list, refresh) => [
          for (final r in list)
            SlotCard(r.slot, status: r.status, extra: [
              if (!history && r.status == 'upcoming')
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _cancel(context, r, refresh),
                    icon: const Icon(Icons.close),
                    label: const Text('Cancel reservation'),
                  ),
                ),
            ]),
        ],
      );
}
