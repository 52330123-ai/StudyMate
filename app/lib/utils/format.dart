import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// "2026-01-05" -> "Mon, 5 Jan"
String niceDate(String isoDate) => DateFormat('EEE, d MMM').format(DateTime.parse(isoDate));

String apiDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

String apiTime(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

TimeOfDay parseTime(String hhmm) {
  final parts = hhmm.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

String timeAgo(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return DateFormat('d MMM, HH:mm').format(time.toLocal());
}
