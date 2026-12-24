import 'package:flutter/material.dart';

import '../models/models.dart';

class SubjectPicker extends StatelessWidget {
  const SubjectPicker({super.key, required this.subjects, required this.selected, required this.onChanged});

  final List<Subject> subjects;
  final Set<int> selected; // edited in place
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final s in subjects)
          FilterChip(
            label: Text(s.name),
            selected: selected.contains(s.id),
            onSelected: (on) {
              on ? selected.add(s.id) : selected.remove(s.id);
              onChanged();
            },
          ),
      ]);
}
