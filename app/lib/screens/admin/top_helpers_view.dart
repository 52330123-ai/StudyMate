import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class TopHelpersView extends StatelessWidget {
  const TopHelpersView({super.key});

  @override
  Widget build(BuildContext context) => AsyncView<List<TopHelper>>(
        load: () => context.read<AuthProvider>().api.topHelpers(),
        isEmpty: (d) => d.isEmpty,
        emptyText: 'No completed tutoring sessions yet.',
        emptyIcon: Icons.emoji_events_outlined,
        header: const [
          Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('How tutors are ranked'),
              subtitle: Text('Completed sessions with at least one student, then students helped, then hours. '
                  'Cancelled and future bookings do not count.'),
            ),
          ),
        ],
        builder: (context, helpers, _) => [
          _BarCard('Completed sessions', helpers, (h) => h.completedSessions.toDouble(), AppColors.indigo),
          _BarCard('Students helped', helpers, (h) => h.studentsHelped.toDouble(), AppColors.teal),
          for (final (i, h) in helpers.indexed)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(h.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${h.completedSessions} sessions • ${h.studentsHelped} students • ${h.hours} h'),
              ),
            ),
        ],
      );
}

class _BarCard extends StatelessWidget {
  const _BarCard(this.title, this.helpers, this.value, this.color);

  final String title;
  final List<TopHelper> helpers;
  final double Function(TopHelper) value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final top = helpers.take(5).toList();
    final highest = top.map(value).fold(1.0, (a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle(title),
          SizedBox(
            height: 200,
            child: BarChart(BarChartData(
              maxY: highest * 1.2,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                enabled: false,
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => Colors.transparent,
                  tooltipPadding: EdgeInsets.zero,
                  tooltipMargin: 2,
                  getTooltipItem: (group, gi, rod, ri) =>
                      BarTooltipItem('${rod.toY.toInt()}', const TextStyle(fontWeight: FontWeight.w700, color: Colors.black)),
                ),
              ),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    getTitlesWidget: (x, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(top[x.toInt()].fullName.split(' ').first, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ),
              ),
              barGroups: [
                for (final (i, h) in top.indexed)
                  BarChartGroupData(x: i, showingTooltipIndicators: [0], barRods: [
                    BarChartRodData(toY: value(h), color: color, width: 26, borderRadius: BorderRadius.circular(6)),
                  ]),
              ],
            )),
          ),
        ]),
      ),
    );
  }
}
