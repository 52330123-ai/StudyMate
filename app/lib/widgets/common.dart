import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? AppColors.danger : AppColors.teal,
    ));
}

Future<bool> confirm(BuildContext context, String title, String message, {String yes = 'Confirm'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

class StateMessage extends StatelessWidget {
  const StateMessage({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(children: [
          Icon(icon, size: 56, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 16)),
          if (action != null) Padding(padding: const EdgeInsets.only(top: 16), child: action),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'upcoming' => ('Upcoming', AppColors.indigo),
      'in_progress' => ('In progress', AppColors.warning),
      'completed' => ('Completed', AppColors.teal),
      'cancelled' => ('Cancelled', AppColors.danger),
      'full' => ('Full', AppColors.danger),
      _ => (status, AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class IconLine extends StatelessWidget {
  const IconLine(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 17, color: AppColors.teal),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}

/// One tutoring session, used by all three panels.
class SlotCard extends StatelessWidget {
  const SlotCard(this.slot, {super.key, this.onTap, this.status, this.extra = const []});

  final Slot slot;
  final VoidCallback? onTap;
  final String? status;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(slot.subjectName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                if (status != null) StatusChip(status!),
              ]),
              IconLine(Icons.person_outline, slot.tutorName),
              IconLine(Icons.schedule, '${niceDate(slot.date)}  •  ${slot.startTime} – ${slot.endTime}'),
              IconLine(Icons.meeting_room_outlined, slot.roomName),
              IconLine(Icons.event_seat_outlined,
                  '${slot.remaining} of ${slot.capacity} seats free'),
              ...extra,
            ]),
          ),
        ),
      );
}

/// A big number with a label, for dashboards.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, required this.icon, this.color = AppColors.indigo});

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: color)),
            Text(label, style: const TextStyle(color: AppColors.muted)),
          ]),
        ),
      );
}

/// Lays tiles out two per row on any phone width.
class TileGrid extends StatelessWidget {
  const TileGrid(this.tiles, {super.key});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final width = (box.maxWidth - 12) / 2;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(spacing: 12, runSpacing: 12, children: [for (final t in tiles) SizedBox(width: width, child: t)]),
        );
      });
}

class Greeting extends StatelessWidget {
  const Greeting({super.key, required this.name, required this.subtitle});
  final String name;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppColors.indigo, AppColors.teal]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hello, $name', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Colors.white70)),
        ]),
      );
}

/// Bottom navigation shared by the three role panels. Each tab is rebuilt when
/// opened, so its data is always fresh.
class RoleShell extends StatefulWidget {
  const RoleShell({super.key, required this.tabs});
  final List<ShellTab> tabs;

  @override
  State<RoleShell> createState() => RoleShellState();
}

class ShellTab {
  const ShellTab(this.title, this.label, this.icon, this.body);
  final String title;
  final String label;
  final IconData icon;
  final Widget Function(void Function(int) goTo) body;
}

class RoleShellState extends State<RoleShell> {
  int _index = 0;

  void goTo(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    final tab = widget.tabs[_index];
    return Scaffold(
      appBar: AppBar(title: Text(tab.title)),
      body: KeyedSubtree(key: ValueKey(_index), child: tab.body(goTo)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: goTo,
        destinations: [for (final t in widget.tabs) NavigationDestination(icon: Icon(t.icon), label: t.label)],
      ),
    );
  }
}
