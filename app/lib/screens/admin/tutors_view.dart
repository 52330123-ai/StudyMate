import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class TutorsView extends StatelessWidget {
  const TutorsView({super.key});

  @override
  Widget build(BuildContext context) => AsyncView<List<TutorEntry>>(
        load: () => context.read<AuthProvider>().api.adminTutors(),
        isEmpty: (d) => d.isEmpty,
        emptyText: 'No peer tutors have registered yet.',
        builder: (context, tutors, _) => [
          for (final t in tutors)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text(t.fullName[0])),
                title: Text(t.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${t.email}\n${t.subjects.join(', ')}\n${t.upcomingSlots} upcoming slot(s) — tap to view'),
                isThreeLine: true,
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TutorSlotsScreen(tutor: t))),
              ),
            ),
        ],
      );
}

/// Declared available time slots of one tutor.
class TutorSlotsScreen extends StatelessWidget {
  const TutorSlotsScreen({super.key, required this.tutor});
  final TutorEntry tutor;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tutor.fullName)),
        body: AsyncView<List<Slot>>(
          load: () => context.read<AuthProvider>().api.adminSlots({'tutor_id': '${tutor.id}'}),
          isEmpty: (d) => d.isEmpty,
          emptyText: 'This tutor has no upcoming availability.',
          header: [if (tutor.bio.isNotEmpty) Card(child: ListTile(title: Text(tutor.bio)))],
          builder: (context, slots, _) => [for (final s in slots) SlotCard(s, status: s.state)],
        ),
      );
}
