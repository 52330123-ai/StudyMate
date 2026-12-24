import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';

class ConfirmationScreen extends StatelessWidget {
  const ConfirmationScreen({super.key, required this.slot});
  final Slot slot;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reservation confirmed')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.check_circle, size: 88, color: AppColors.teal),
            const SizedBox(height: 16),
            const Text('Your seat is reserved!',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                title: Text('${slot.subjectName} with ${slot.tutorName}'),
                subtitle: Text('${niceDate(slot.date)}, ${slot.startTime} – ${slot.endTime}\n${slot.roomName}'),
              ),
            ),
            const Text('You will be reminded one hour before it begins.', textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
          ]),
        ),
      );
}
