import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'slot_form_screen.dart';

class MySlotsView extends StatefulWidget {
  const MySlotsView({super.key});

  @override
  State<MySlotsView> createState() => _MySlotsViewState();
}

class _MySlotsViewState extends State<MySlotsView> {
  int _version = 0;

  Future<void> _openForm([Slot? slot]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SlotFormScreen(slot: slot)));
    if (saved == true && mounted) setState(() => _version++);
  }

  Future<void> _delete(Slot slot, VoidCallback refresh) async {
    final api = context.read<AuthProvider>().api;
    if (!await confirm(context, 'Delete this slot?', '${slot.subjectName}, ${slot.date} ${slot.startTime}', yes: 'Delete')) {
      return;
    }
    try {
      await api.deleteSlot(slot.id);
      if (mounted) showMessage(context, 'Slot deleted.');
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openForm,
          icon: const Icon(Icons.add),
          label: const Text('New slot'),
        ),
        body: AsyncView<List<Slot>>(
          key: ValueKey(_version),
          load: () => context.read<AuthProvider>().api.mySlots(),
          isEmpty: (d) => d.isEmpty,
          emptyText: 'You have no availability yet.\nTap "New slot" to add one.',
          emptyIcon: Icons.calendar_month_outlined,
          builder: (context, slots, refresh) => [
            for (final slot in slots)
              SlotCard(slot, status: slot.state, extra: [
                if (slot.booked > 0)
                  const IconLine(Icons.lock_outline, 'Reserved by students: cannot be changed or deleted.')
                else if (slot.state == 'upcoming')
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton.icon(onPressed: () => _openForm(slot), icon: const Icon(Icons.edit), label: const Text('Edit')),
                    TextButton.icon(
                      onPressed: () => _delete(slot, refresh),
                      style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                    ),
                  ]),
              ]),
          ],
        ),
      );
}
