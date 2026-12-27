import 'package:material_ui/material_ui.dart';

import '../../domain/models/activity_models.dart';

/// Opens a date picker anchored to Beijing calendar dates and returns `YYYY-MM-DD`.
Future<String?> pickBeijingExpiryDate(
  BuildContext context, {
  required DateTime now,
  String? currentExpiresAt,
}) async {
  final current = now.toUtc().add(const Duration(hours: 8));
  final firstDate = DateTime(current.year, current.month, current.day);
  final lastDate = DateTime(2035, 12, 31);
  var initialDate = firstDate.add(const Duration(days: 7));
  if (currentExpiresAt != null) {
    final parsed = parseActivityExpiryUtc(currentExpiresAt);
    if (parsed != null) {
      final bj = parsed
          .subtract(const Duration(seconds: 1))
          .add(const Duration(hours: 8));
      final candidate = DateTime(bj.year, bj.month, bj.day);
      if (!candidate.isBefore(firstDate) && !candidate.isAfter(lastDate)) {
        initialDate = candidate;
      }
    }
  }
  final picked = await showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    helpText: '选择活动截止日期（北京时间当日结束）',
  );
  if (picked == null) return null;
  final y = picked.year.toString().padLeft(4, '0');
  final m = picked.month.toString().padLeft(2, '0');
  final d = picked.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
