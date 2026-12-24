import 'package:flutter/material.dart';

import '../models/models.dart';
import '../utils/format.dart';

/// A dropdown with an "All ..." entry.
class FilterDropdown extends StatelessWidget {
  const FilterDropdown({super.key, required this.label, required this.value, required this.items, required this.onChanged});

  final String label;
  final int? value;
  final Map<int, String> items;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int?>(
        key: ValueKey('$label-$value-${items.length}'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<int?>(value: null, child: Text('All')),
          for (final entry in items.entries)
            DropdownMenuItem<int?>(value: entry.key, child: Text(entry.value, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged,
      );
}

class DateFilterButton extends StatelessWidget {
  const DateFilterButton({super.key, required this.date, required this.onChanged});

  final DateTime? date;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = date;
    return InputChip(
      avatar: const Icon(Icons.calendar_today, size: 18),
      label: Text(selected == null ? 'Any date' : niceDate(apiDate(selected))),
      onPressed: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: selected ?? now,
          firstDate: now.subtract(const Duration(days: 365)),
          lastDate: now.add(const Duration(days: 180)),
        );
        if (picked != null) onChanged(picked);
      },
      onDeleted: selected == null ? null : () => onChanged(null),
    );
  }
}

/// The values currently chosen in a filter bar.
class SlotFilters {
  int? subjectId;
  int? roomId;
  DateTime? date;

  Map<String, String> toQuery() => {
        if (subjectId != null) 'subject_id': '$subjectId',
        if (roomId != null) 'room_id': '$roomId',
        if (date != null) 'date': apiDate(date!),
      };
}

Map<int, String> subjectItems(List<Subject> subjects) => {for (final s in subjects) s.id: s.name};
Map<int, String> roomItems(List<Room> rooms) => {for (final r in rooms) r.id: r.name};
