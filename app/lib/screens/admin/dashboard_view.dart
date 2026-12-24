import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../shared/account_card.dart';

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) => AsyncView<AdminStats>(
        load: () => context.read<AuthProvider>().api.adminStats(),
        builder: (context, stats, _) => [
          TileGrid([
            StatTile(label: 'Students', value: '${stats.students}', icon: Icons.school),
            StatTile(label: 'Peer tutors', value: '${stats.tutors}', icon: Icons.co_present, color: AppColors.teal),
            StatTile(label: 'Reservations', value: '${stats.reservationsTotal}', icon: Icons.event_note),
            StatTile(label: 'Cancelled', value: '${stats.reservationsCancelled}', icon: Icons.event_busy, color: AppColors.danger),
            StatTile(label: 'Upcoming sessions', value: '${stats.upcomingSessions}', icon: Icons.upcoming, color: AppColors.warning),
            StatTile(label: 'Completed sessions', value: '${stats.completedSessions}', icon: Icons.task_alt, color: AppColors.teal),
          ]),
          SubjectChart(stats.perSubject),
          const SizedBox(height: 4),
          const AccountCard(),
        ],
      );
}

/// Donut chart of active reservations per subject.
class SubjectChart extends StatelessWidget {
  const SubjectChart(this.data, {super.key});
  final Map<String, int> data;

  @override
  Widget build(BuildContext context) {
    final total = data.values.fold(0, (a, b) => a + b);
    final entries = data.entries.toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Reservations per subject'),
          if (total == 0)
            const Text('No reservations yet.')
          else
            SizedBox(
              height: 200,
              child: PieChart(PieChartData(sectionsSpace: 2, centerSpaceRadius: 48, sections: [
                for (final (i, e) in entries.indexed)
                  if (e.value > 0)
                    PieChartSectionData(
                      value: e.value.toDouble(),
                      title: '${e.value}',
                      color: AppColors.chart[i % AppColors.chart.length],
                      radius: 46,
                      titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
              ])),
            ),
          const SizedBox(height: 12),
          for (final (i, e) in entries.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Icon(Icons.circle, size: 12, color: AppColors.chart[i % AppColors.chart.length]),
                const SizedBox(width: 8),
                Expanded(child: Text(e.key)),
                Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
        ]),
      ),
    );
  }
}
