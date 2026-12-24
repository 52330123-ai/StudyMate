import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';
import 'filtered_list.dart';

class AvailabilityView extends StatelessWidget {
  const AvailabilityView({super.key});

  @override
  Widget build(BuildContext context) => FilteredList<Slot>(
        load: (query) => context.read<AuthProvider>().api.adminSlots(query),
        emptyText: 'No availability matches these filters.',
        itemBuilder: (slot) => SlotCard(slot, status: slot.state),
      );
}
