import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/async_view.dart';
import '../../widgets/filters.dart';

/// Subject / room / date filters above a list. Used by the admin screens.
class FilteredList<T> extends StatefulWidget {
  const FilteredList({super.key, required this.load, required this.itemBuilder, required this.emptyText});

  final Future<List<T>> Function(Map<String, String> query) load;
  final Widget Function(T item) itemBuilder;
  final String emptyText;

  @override
  State<FilteredList<T>> createState() => _FilteredListState<T>();
}

class _FilteredListState<T> extends State<FilteredList<T>> {
  final _filters = SlotFilters();
  List<Subject> _subjects = [];
  List<Room> _rooms = [];
  int _version = 0;

  Future<List<T>> _load() async {
    final api = context.read<AuthProvider>().api;
    if (_subjects.isEmpty) {
      final subjects = await api.subjects();
      final rooms = await api.rooms();
      if (mounted) {
        setState(() {
          _subjects = subjects;
          _rooms = rooms;
        });
      }
    }
    return widget.load(_filters.toQuery());
  }

  void _apply(VoidCallback change) => setState(() {
        change();
        _version++;
      });

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: FilterDropdown(
                  label: 'Subject',
                  value: _filters.subjectId,
                  items: subjectItems(_subjects),
                  onChanged: (v) => _apply(() => _filters.subjectId = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilterDropdown(
                  label: 'Room',
                  value: _filters.roomId,
                  items: roomItems(_rooms),
                  onChanged: (v) => _apply(() => _filters.roomId = v),
                ),
              ),
            ]),
            DateFilterButton(date: _filters.date, onChanged: (d) => _apply(() => _filters.date = d)),
          ]),
        ),
        Expanded(
          child: AsyncView<List<T>>(
            key: ValueKey(_version),
            load: _load,
            isEmpty: (d) => d.isEmpty,
            emptyText: widget.emptyText,
            builder: (context, items, _) => [for (final item in items) widget.itemBuilder(item)],
          ),
        ),
      ]);
}
