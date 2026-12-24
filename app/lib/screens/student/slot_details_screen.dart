import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'confirmation_screen.dart';

class SlotDetailsScreen extends StatefulWidget {
  const SlotDetailsScreen({super.key, required this.slotId});
  final int slotId;

  @override
  State<SlotDetailsScreen> createState() => _SlotDetailsScreenState();
}

class _SlotDetailsScreenState extends State<SlotDetailsScreen> {
  bool _busy = false;

  Future<void> _reserve(Slot slot, VoidCallback refresh) async {
    final ok = await confirm(context, 'Reserve this session?',
        '${slot.subjectName} with ${slot.tutorName}\n${niceDate(slot.date)}, ${slot.startTime} – ${slot.endTime}\n${slot.roomName}',
        yes: 'Reserve');
    if (!ok || !mounted) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    try {
      await auth.api.reserve(slot.id);
      await auth.syncReminders();
      if (!mounted) return;
      await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => ConfirmationScreen(slot: slot)));
    } catch (e) {
      if (!mounted) return;
      showMessage(context, '$e', error: true);
      setState(() => _busy = false);
      refresh(); // seats may have changed
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Session details')),
        body: AsyncView<Slot>(
          load: () => context.read<AuthProvider>().api.slot(widget.slotId),
          builder: (context, slot, refresh) => [
            SlotCard(slot, status: slot.remaining == 0 ? 'full' : slot.state),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SectionTitle('Peer tutor'),
                  Text(slot.tutorName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(slot.tutorBio.isEmpty ? 'No introduction yet.' : slot.tutorBio),
                  if (slot.notes.isNotEmpty) IconLine(Icons.notes, slot.notes),
                  const SectionTitle('Room'),
                  Text('${slot.roomName} — ${slot.roomLocation}'),
                  Text('Capacity ${slot.capacity}, ${slot.remaining} seat(s) remaining'),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: slot.booked / slot.capacity,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                    color: slot.remaining == 0 ? AppColors.danger : AppColors.teal,
                  ),
                ]),
              ),
            ),
            if (slot.myReservationId != null)
              const StateMessage(icon: Icons.check_circle_outline, text: 'You have reserved this session.')
            else
              FilledButton(
                onPressed: _busy || slot.remaining == 0 || slot.state != 'upcoming' ? null : () => _reserve(slot, refresh),
                child: Text(slot.remaining == 0 ? 'Session full' : 'Reserve my seat'),
              ),
          ],
        ),
      );
}
