import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../utils/format.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

/// Create a new availability slot, or edit [slot].
class SlotFormScreen extends StatefulWidget {
  const SlotFormScreen({super.key, this.slot});
  final Slot? slot;

  @override
  State<SlotFormScreen> createState() => _SlotFormScreenState();
}

class _SlotFormScreenState extends State<SlotFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _notes = TextEditingController(text: widget.slot?.notes ?? '');
  late int? _subjectId = widget.slot?.subjectId;
  late int? _roomId = widget.slot?.roomId;
  late DateTime? _date = widget.slot == null ? null : DateTime.parse(widget.slot!.date);
  late TimeOfDay? _start = widget.slot == null ? null : parseTime(widget.slot!.startTime);
  late TimeOfDay? _end = widget.slot == null ? null : parseTime(widget.slot!.endTime);
  bool _busy = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 180)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (isStart ? _start : _end) ?? _start ?? const TimeOfDay(hour: 10, minute: 0),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
        _end ??= TimeOfDay(hour: (picked.hour + 1) % 24, minute: picked.minute);
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_date == null || _start == null || _end == null) {
      showMessage(context, 'Choose the date, start time and end time.', error: true);
      return;
    }
    if (apiTime(_end!).compareTo(apiTime(_start!)) <= 0) {
      showMessage(context, 'The end time must be after the start time.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().api.saveSlot({
        'subject_id': _subjectId,
        'room_id': _roomId,
        'date': apiDate(_date!),
        'start_time': apiTime(_start!),
        'end_time': apiTime(_end!),
        'notes': _notes.text.trim(),
      }, id: widget.slot?.id);
      if (!mounted) return;
      showMessage(context, 'Slot saved.');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      showMessage(context, '$e', error: true);
      setState(() => _busy = false);
    }
  }

  Widget _picker(IconData icon, String label, String? value, VoidCallback onTap) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(label),
          subtitle: Text(value ?? 'Tap to choose'),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthProvider>().api;
    return Scaffold(
      appBar: AppBar(title: Text(widget.slot == null ? 'New availability' : 'Edit slot')),
      body: AsyncView<(TutorProfile, List<Room>)>(
        load: () async => (await api.tutorProfile(), await api.rooms()),
        builder: (context, data, _) {
          final (profile, rooms) = data;
          return [
            Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 4),
                DropdownButtonFormField<int>(
                  initialValue: profile.subjects.any((s) => s.id == _subjectId) ? _subjectId : null,
                  decoration: const InputDecoration(labelText: 'Subject'),
                  items: [for (final s in profile.subjects) DropdownMenuItem(value: s.id, child: Text(s.name))],
                  onChanged: (v) => _subjectId = v,
                  validator: (v) => v == null ? 'Choose a subject' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _roomId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Room'),
                  items: [
                    for (final r in rooms)
                      DropdownMenuItem(value: r.id, child: Text('${r.name} (${r.capacity} seats)'))
                  ],
                  onChanged: (v) => _roomId = v,
                  validator: (v) => v == null ? 'Choose a room' : null,
                ),
                const SizedBox(height: 12),
                _picker(Icons.calendar_today, 'Date', _date == null ? null : niceDate(apiDate(_date!)), _pickDate),
                _picker(Icons.play_arrow, 'Start time', _start == null ? null : apiTime(_start!), () => _pickTime(true)),
                _picker(Icons.stop, 'End time', _end == null ? null : apiTime(_end!), () => _pickTime(false)),
                TextFormField(
                  controller: _notes,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Topic or notes (optional)'),
                ),
                const SizedBox(height: 8),
                FilledButton(onPressed: _busy ? null : _save, child: const Text('Save slot')),
              ]),
            ),
          ];
        },
      ),
    );
  }
}
