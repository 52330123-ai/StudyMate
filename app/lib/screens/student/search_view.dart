import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../utils/format.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/filters.dart';
import 'slot_details_screen.dart';

/// Preferred time windows offered to the student.
enum TimeWindow {
  any('Any time', null, null),
  morning('Morning 08–12', '08:00', '12:00'),
  afternoon('Afternoon 12–17', '12:00', '17:00'),
  evening('Evening 17–22', '17:00', '22:00'),
  custom('Custom…', null, null);

  const TimeWindow(this.label, this.from, this.to);
  final String label;
  final String? from;
  final String? to;
}

class SearchView extends StatefulWidget {
  const SearchView({super.key});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final _filters = SlotFilters();
  TimeWindow _window = TimeWindow.any;
  String? _from;
  String? _to;
  List<Subject> _subjects = [];
  int _version = 0;

  Future<List<Slot>> _load() async {
    final api = context.read<AuthProvider>().api;
    if (_subjects.isEmpty) {
      final subjects = await api.subjects();
      if (mounted) setState(() => _subjects = subjects);
    }
    return api.searchSlots({
      ..._filters.toQuery(),
      'from': ?_from,
      'to': ?_to,
    });
  }

  void _apply(VoidCallback change) => setState(() {
        change();
        _version++; // reload the results
      });

  Future<void> _chooseWindow(TimeWindow window) async {
    var from = window.from;
    var to = window.to;
    if (window == TimeWindow.custom) {
      final start = await showTimePicker(context: context, initialTime: parseTime('09:00'), helpText: 'Earliest start');
      if (start == null || !mounted) return;
      final end = await showTimePicker(context: context, initialTime: parseTime('17:00'), helpText: 'Latest end');
      if (end == null || !mounted) return;
      from = apiTime(start);
      to = apiTime(end);
      if (to.compareTo(from) <= 0) {
        showMessage(context, 'The end time must be after the start time.', error: true);
        return;
      }
    }
    _apply(() {
      _window = window;
      _from = from;
      _to = to;
    });
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilterDropdown(
              label: 'Subject',
              value: _filters.subjectId,
              items: subjectItems(_subjects),
              onChanged: (v) => _apply(() => _filters.subjectId = v),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              DateFilterButton(date: _filters.date, onChanged: (d) => _apply(() => _filters.date = d)),
              PopupMenuButton<TimeWindow>(
                onSelected: _chooseWindow,
                itemBuilder: (_) => [for (final w in TimeWindow.values) PopupMenuItem(value: w, child: Text(w.label))],
                child: Chip(
                  avatar: const Icon(Icons.access_time, size: 18),
                  label: Text(_window == TimeWindow.custom ? '$_from – $_to' : _window.label),
                ),
              ),
            ]),
          ]),
        ),
        Expanded(
          child: AsyncView<List<Slot>>(
            key: ValueKey(_version),
            load: _load,
            isEmpty: (d) => d.isEmpty,
            emptyText: 'No available sessions match these preferences.\nTry another subject, date or time.',
            emptyIcon: Icons.search_off,
            builder: (context, slots, refresh) => [
              for (final slot in slots)
                SlotCard(slot, onTap: () async {
                  await Navigator.push(
                      context, MaterialPageRoute<void>(builder: (_) => SlotDetailsScreen(slotId: slot.id)));
                  refresh();
                }),
            ],
          ),
        ),
      ]);
}
